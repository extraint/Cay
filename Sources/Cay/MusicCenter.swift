import AppKit
import CayCore
import Observation
import SwiftUI

/// Follows whatever is playing, in an app or on a website. If macOS stops allowing that, it still follows Spotify and Apple Music.
@MainActor @Observable final class MusicCenter {
    private(set) var track: Track?
    /// Set when the player is controlled with AppleScript.
    private(set) var player: Player?
    /// The app the music comes from.
    private(set) var app: String?
    private(set) var artwork: NSImage?
    private(set) var tint = Color.white
    /// macOS asks once whether Cay may control the player. True after a "no".
    private(set) var isBlocked = false
    /// When `track.position` was right.
    private(set) var measured = Date()

    @ObservationIgnored private let run: @Sendable (String) async throws -> String
    @ObservationIgnored private let adapter = Adapter()
    @ObservationIgnored private var feed = NowPlayingFeed()
    @ObservationIgnored private var hasNews = false
    @ObservationIgnored private var restarts = 0
    @ObservationIgnored private let bridge = NotificationBridge()
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var expiry: Task<Void, Never>?

    init(run: @escaping @Sendable (String) async throws -> String = Script.run) { self.run = run }

    var appName: String? {
        app.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }?.deletingPathExtension().lastPathComponent
    }

    func start() {
        let isListening = adapter.listen { [weak self] in self?.read($0) } onEnd: { [weak self] in
            guard let self else { return }
            // It may have been closed by accident. If it never worked, or keeps stopping, do without.
            restarts += 1
            guard hasNews, restarts < 5 else { return followPlayers() }
            Task {
                try? await Task.sleep(for: .seconds(2))
                self.start()
            }
        }
        if !isListening { followPlayers() }
    }

    func stop() { adapter.stop() }

    func read(_ line: Data) {
        guard feed.read(line) else { return }
        hasNews = true
        guard let item = feed.item else {
            if app != nil { clear() }
            return
        }
        // A paused song that was cleared after a while stays away until it plays.
        if track == nil, !item.track.isPlaying { return }
        show(item.track, from: nil, app: item.app)
        measured = min(Date(), item.measured)
        if let data = item.artwork, data != artworkData, let image = NSImage(data: data) {
            setArtwork(image)
            artworkData = data
        }
    }

    @ObservationIgnored private var artworkData: Data?

    private func followPlayers() {
        for player in Player.allCases {
            bridge.listen(player.notification) { [weak self] info in self?.announce(player, info) }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { if let self, id == self.player?.bundleID { self.clear() } }
        }
        // Something may already be playing. Asking a closed app would open it.
        Task {
            for player in Player.allCases where track == nil && Self.isOpen(player) { await refresh(player) }
        }
    }

    static func isOpen(_ player: Player) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleID).isEmpty
    }

    func position(at now: Date) -> TimeInterval {
        guard let track else { return 0 }
        let moved = track.isPlaying ? now.timeIntervalSince(measured) : 0
        return min(track.length > 0 ? track.length : .infinity, max(0, track.position + moved))
    }

    func announce(_ player: Player, _ info: [String: Any]) {
        guard let new = player.track(from: info) else {
            if player == self.player { clear() }
            return
        }
        // A paused player doesn't take over from one that is playing.
        if !new.isPlaying, let current = self.player, current != player, track?.isPlaying == true { return }
        show(new, from: player)
        Task { await refresh(player) }
    }

    func refresh(_ player: Player) async {
        generation += 1
        let mine = generation
        do {
            let text = try await run(player.statusScript)
            // A newer song or player has been announced in the meantime.
            guard mine == generation else { return }
            isBlocked = false
            guard var new = Player.track(fromStatus: text) else { return }
            if !new.isPlaying, let current = self.player, current != player, track?.isPlaying == true { return }
            if new.length == 0 { new.length = track?.length ?? 0 }
            let needsArtwork = artwork == nil || !new.isSameSong(as: track)
            show(new, from: player)
            guard needsArtwork else { return }
            let data: Data? = if let url = new.artworkURL, url.scheme == "https" {
                try? await URLSession.shared.data(from: url).0
            } else if player == .music {
                Player.data(fromHex: (try? await run(Player.musicArtworkScript)) ?? "")
            } else { nil }
            guard mine == generation, let image = data.flatMap(NSImage.init(data:)) else { return }
            setArtwork(image)
        } catch Script.Failure.notAllowed {
            if mine == generation { isBlocked = true }
        } catch {
            // The player is starting or closing. The next announcement tries again.
        }
    }

    func send(_ command: Player.Command) {
        // Shown at once, then corrected by the player's own announcement.
        switch command {
        case .playPause: freeze(); track?.isPlaying.toggle()
        case .seek(let seconds): track?.position = seconds; measured = Date()
        case .next, .previous: break
        }
        // The sample song has no app.
        guard app != nil else { return }
        guard let player else { return adapter.send(command.adapterArguments) }
        let script = player.script(command)
        Task {
            do { _ = try await run(script) } catch Script.Failure.notAllowed { isBlocked = true } catch {}
            await refresh(player)
        }
    }

    /// Without a player it is only a sample, and nothing gets controlled.
    func show(_ new: Track, from player: Player?, app: String? = nil) {
        if !new.isSameSong(as: track) { artwork = nil; artworkData = nil; tint = .white }
        self.app = app ?? player?.bundleID
        track = new
        self.player = player
        measured = Date()
        expiry?.cancel()
        // A song that stays paused stops being an activity after a while.
        if !new.isPlaying {
            expiry = Task {
                try? await Task.sleep(for: .seconds(120))
                if !Task.isCancelled { clear() }
            }
        }
    }

    func setArtwork(_ image: NSImage) {
        artwork = image
        tint = image.averageTint
    }

    func clear() {
        generation += 1
        expiry?.cancel()
        track = nil
        player = nil
        app = nil
        artwork = nil
        artworkData = nil
    }

    private func freeze() {
        // Worked out first: reading the track while changing it crashes.
        let now = Date(), position = position(at: now)
        track?.position = position
        measured = now
    }
}

/// Distributed notifications only reach a background app when it asks for immediate delivery, which needs a selector.
private final class NotificationBridge: NSObject {
    private var handlers: [String: @MainActor ([String: Any]) -> Void] = [:]

    func listen(_ name: String, _ handler: @escaping @MainActor ([String: Any]) -> Void) {
        handlers[name] = handler
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(received), name: Notification.Name(name), object: nil,
                                                            suspensionBehavior: .deliverImmediately)
    }

    @objc private func received(_ note: Notification) {
        let info = note.userInfo as? [String: Any] ?? [:]
        MainActor.assumeIsolated { handlers[note.name.rawValue]?(info) }
    }
}

/// Runs AppleScript in its own process, so a player that hangs can't freeze the island.
enum Script {
    enum Failure: Error { case notAllowed, other(String) }

    @Sendable static func run(_ source: String) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let process = Process(), output = Pipe(), errors = Pipe()
            process.executableURL = URL(filePath: "/usr/bin/osascript")
            process.arguments = ["-e", source]
            process.standardOutput = output
            process.standardError = errors
            try process.run()
            // Long enough to answer macOS's permission question.
            let limit = DispatchWorkItem { process.terminate() }
            DispatchQueue.global().asyncAfter(deadline: .now() + 90, execute: limit)
            let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let problem = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            limit.cancel()
            guard process.terminationStatus == 0 else { throw problem.contains("-1743") ? Failure.notAllowed : Failure.other(problem) }
            return text
        }.value
    }
}

extension NSImage {
    /// The cover's average colour, light enough to read on black.
    var averageTint: Color {
        guard let image = cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return .white }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let pixel = context.data?.assumingMemoryBound(to: UInt8.self) else { return .white }
        let color = NSColor(deviceRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255, blue: CGFloat(pixel[2]) / 255, alpha: 1)
        return Color(hue: color.hueComponent, saturation: min(0.65, color.saturationComponent * 1.3), brightness: max(0.85, color.brightnessComponent))
    }
}
