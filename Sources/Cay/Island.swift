import AppKit
import CayCore
import Observation

enum Look: String, CaseIterable, Identifiable {
    case normal, glass, siri
    var id: Self { self }
    var name: String {
        switch self {
        case .normal: "Normal"
        case .glass: "Liquid Glass"
        case .siri: "Siri"
        }
    }
}

/// Everything the island shows.
@MainActor @Observable final class Island {
    var cutout = Cutout.floating(menuBar: 28)
    let music: MusicCenter
    private(set) var timer: Countdown?
    private(set) var isRinging = false
    private(set) var isExpanded = false
    private(set) var hidden: Set<Activity> = []
    var look: Look { didSet { defaults.set(look.rawValue, forKey: "look") } }
    var showsWhenIdle: Bool { didSet { defaults.set(showsWhenIdle, forKey: "showsWhenIdle") } }

    // MARK: Notifications

    /// The latest one. It stays here while it fades out.
    private(set) var notice: Notice?
    private(set) var isShowingNotice = false
    /// More that came in while one was showing.
    private(set) var moreNotices = 0
    var showsNotices: Bool { didSet { defaults.set(showsNotices, forKey: "showsNotices") } }
    /// Apps that have sent something, and whether Cay shows them.
    private(set) var noticeApps: [String: Bool] { didSet { defaults.set(noticeApps, forKey: "noticeApps") } }
    @ObservationIgnored private var noticeTimeout: Task<Void, Never>?
    @ObservationIgnored private var openNoticeAction: () -> Void = {}

    func show(_ new: Notice, open: @escaping () -> Void = {}) {
        guard showsNotices else { return }
        if noticeApps[new.app] == nil { noticeApps[new.app] = true }
        guard noticeApps[new.app] == true else { return }
        moreNotices = isShowingNotice ? moreNotices + 1 : 0
        notice = new
        openNoticeAction = open
        isShowingNotice = true
        holdNotice(false)
    }

    /// Stays while the pointer is on it.
    func holdNotice(_ isHeld: Bool) {
        noticeTimeout?.cancel()
        guard isShowingNotice, !isHeld else { return }
        noticeTimeout = Task {
            try? await Task.sleep(for: .seconds(noticeSeconds))
            if !Task.isCancelled { dismissNotice() }
        }
    }

    @ObservationIgnored var noticeSeconds = 5.5

    func dismissNotice() {
        noticeTimeout?.cancel()
        isShowingNotice = false
    }

    func openNotice() {
        dismissNotice()
        openNoticeAction()
    }

    /// Shows a made-up message, even with notifications off.
    func previewNotice() {
        collapse()
        moreNotices = 0
        notice = Notice(app: "Messages", title: "Ana", body: "Are you coming tonight? We saved you a seat right next to the stage 🎶")
        openNoticeAction = {}
        isShowingNotice = true
        holdNotice(false)
    }

    func setShows(_ app: String, _ isOn: Bool) { noticeApps[app] = isOn }

    /// The timer's length, while it runs or rings.
    private(set) var timerLength: TimeInterval = 0

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var alarm: Task<Void, Never>?
    @ObservationIgnored private var previewing: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, music: MusicCenter? = nil) {
        self.defaults = defaults
        self.music = music ?? MusicCenter()
        look = defaults.string(forKey: "look").flatMap(Look.init) ?? .normal
        showsNotices = defaults.bool(forKey: "showsNotices")
        noticeApps = defaults.dictionary(forKey: "noticeApps") as? [String: Bool] ?? [:]
        showsWhenIdle = defaults.object(forKey: "showsWhenIdle") as? Bool ?? true
    }

    var layout: IslandLayout { IslandLayout(cutout) }

    var activities: [Activity] {
        var result: [Activity] = []
        if music.track != nil, !hidden.contains(.music) { result.append(.music) }
        if timer != nil || isRinging, !hidden.contains(.timer) { result.append(.timer) }
        return result
    }

    var stage: Stage {
        let active = activities
        if isRinging { return .expanded(.timer) }
        // An island that is being used isn't interrupted.
        if isShowingNotice, !isExpanded { return .notice }
        guard let first = active.first else { return isExpanded ? .shortcuts : .idle }
        return isExpanded ? .expanded(focus.flatMap { active.contains($0) ? $0 : nil } ?? first) : .compact(first, second: active.dropFirst().first)
    }

    /// The activity that was clicked.
    private(set) var focus: Activity?
    var isVisible: Bool { stage != .idle || cutout.isReal || showsWhenIdle }

    func expand(_ activity: Activity? = nil) {
        focus = activity
        isExpanded = true
        if activity == .music || activities.first == .music, let player = music.player { Task { await music.refresh(player) } }
    }

    func collapse() { isExpanded = false }

    /// Hides an activity until it ends, as Apple's island does.
    func hide(_ activity: Activity) {
        if activity == .timer, isRinging { return stopTimer() }
        hidden.insert(activity)
        collapse()
        watchForEnd(of: activity)
    }

    var current: Activity? {
        switch stage {
        case .compact(let activity, _), .expanded(let activity): activity
        case .idle, .shortcuts, .notice: nil
        }
    }

    private func watchForEnd(of activity: Activity) {
        withObservationTracking {
            _ = music.track == nil
            _ = timer == nil
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                let ended = activity == .music ? self.music.track == nil : self.timer == nil && !self.isRinging
                if ended { self.hidden.remove(activity) } else if self.hidden.contains(activity) { self.watchForEnd(of: activity) }
            }
        }
    }

    // MARK: Timer

    func startTimer(_ seconds: TimeInterval) {
        stopTimer()
        timerLength = seconds
        timer = Countdown(seconds: seconds)
        schedule()
    }

    func pauseTimer() {
        timer?.togglePause()
        schedule()
    }

    func stopTimer() {
        alarm?.cancel()
        timer = nil
        isRinging = false
        hidden.remove(.timer)
    }

    private func schedule() {
        alarm?.cancel()
        guard let timer, !timer.isPaused else { return }
        alarm = Task {
            // Checks the clock again after waking, because sleeping Macs stop counting.
            while let left = self.timer?.left(), left > 0 {
                try? await Task.sleep(for: .seconds(min(left, 5)))
                if Task.isCancelled { return }
            }
            self.timer = nil
            hidden.remove(.timer)
            isRinging = true
            for _ in 0..<20 {
                NSSound(named: "Glass")?.play()
                try? await Task.sleep(for: .seconds(1.5))
                if Task.isCancelled { return }
            }
            isRinging = false
        }
    }

    // MARK: Other

    /// Shows a made-up song for a few seconds, to try out a look. Never replaces real music.
    func preview(seconds: Double = 6) {
        guard music.track == nil || previewing != nil else { return expand(.music) }
        previewing?.cancel()
        music.show(Track(title: "Low Tide", artist: "Cay", length: 214, position: 84), from: nil)
        music.setArtwork(Self.sampleCover)
        expand(.music)
        previewing = Task {
            try? await Task.sleep(for: .seconds(seconds))
            if Task.isCancelled { return }
            previewing = nil
            collapse()
            if music.track?.title == "Low Tide" { music.clear() }
        }
    }

    static let sampleCover = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { bounds in
        NSGradient(colors: [.systemOrange, .systemPink, .systemIndigo])?.draw(in: bounds, angle: 65)
        NSColor.white.withAlphaComponent(0.9).setFill()
        NSBezierPath(ovalIn: NSRect(x: 38, y: 48, width: 44, height: 44)).fill()
        return true
    }

    func openPlayer() {
        guard let id = music.app, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
        collapse()
    }

    func openSiri() { openSystemApp("/System/Applications/Siri.app") }

    /// Spotlight can't be opened like an app, so this presses its shortcut. macOS asks for permission the first time.
    func openSpotlight() {
        collapse()
        guard CGPreflightPostEventAccess() else {
            CGRequestPostEventAccess()
            return
        }
        // The shortcut as set in System Settings: a character, a key and its modifiers. ⌘Space if it was never changed.
        let all = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys")
        let value = (all?["64"] as? [String: Any])?["value"] as? [String: Any]
        let saved = value?["parameters"] as? [NSNumber] ?? []
        let key = saved.count == 3 ? CGKeyCode(truncatingIfNeeded: saved[1].intValue) : 49
        let flags = saved.count == 3 ? CGEventFlags(rawValue: saved[2].uint64Value) : .maskCommand
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private func openSystemApp(_ path: String) {
        NSWorkspace.shared.openApplication(at: URL(filePath: path), configuration: .init())
        collapse()
    }
}
