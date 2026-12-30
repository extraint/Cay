import AppKit
import CayCore
import SwiftUI

struct IslandView: View {
    /// Called when the window has to change size.
    private let resize: () -> Void
    @Environment(Island.self) private var island
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    @Namespace private var space

    init(resize: @escaping () -> Void = {}) { self.resize = resize }

    var body: some View {
        let stage = island.stage, layout = island.layout, size = layout.size(stage)
        // Glass cut to the flared shape doesn't take clicks.
        let flare = island.look == .normal ? layout.flare(stage) : 0, large = stage.isLarge
        let shape = IslandShape(radius: layout.cornerRadius(stage), flare: flare, isAttached: layout.cutout.isReal)
        ZStack(alignment: .top) {
            content(stage)
                .padding(.top, large ? layout.topInset : 0)
                .frame(width: size.width, height: size.height)
                .id(name(of: stage))
                .transition(.blurReplace)
        }
        .frame(width: size.width + flare * 2, height: size.height)
        .clipShape(shape)
        .background { Backdrop(image: island.music.artwork).opacity(stage == .expanded(.music) ? [.normal: 0.75, .glass: 0.35][island.look] ?? 0 : 0).clipShape(shape) }
        .background { Surface(look: island.look, shape: shape, isMoving: isMoving && !reduceMotion, hasShadow: large) }
        .overlay { if large { shape.stroke(.white.opacity(0.14), lineWidth: 1).clipShape(shape).allowsHitTesting(false) } }
        .contentShape(shape)
        .onTapGesture {
            if stage == .notice { island.openNotice() } else if !island.isExpanded { island.expand() }
        }
        .overlay(alignment: .trailing) {
            if case .compact(_, let second?) = stage {
                Bubble(activity: second)
                    .frame(width: layout.cutout.height, height: layout.cutout.height)
                    .background { Surface(look: island.look, shape: Circle(), isMoving: isMoving && !reduceMotion) }
                    .contentShape(Circle())
                    .onTapGesture { island.expand(second) }
                    .offset(x: IslandLayout.bubbleSpacing + layout.cutout.height)
                    .transition(AnyTransition.scale.combined(with: .opacity))
            }
        }
        .scaleEffect(isHovered && !large && !layout.cutout.isReal && !reduceMotion ? 1.05 : 1, anchor: .top)
        .onHover {
            isHovered = $0
            island.holdNotice($0)
        }
        .padding(.top, layout.cutout.gap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.26), value: stage)
        .animation(.spring(duration: 0.25), value: isHovered)
        .opacity(island.isVisible ? 1 : 0)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .onChange(of: WindowState(island)) { resize() }
    }

    private var isMoving: Bool { island.isRinging || island.music.track?.isPlaying == true || island.stage == .shortcuts }

    /// A second activity coming or going doesn't replace the first one's content.
    private func name(of stage: Stage) -> String {
        if case .compact(let activity, _) = stage { "compact \(activity)" } else { "\(stage)" }
    }

    @ViewBuilder private func content(_ stage: Stage) -> some View {
        switch stage {
        case .idle: Color.clear.accessibilityElement().accessibilityLabel("Dynamic Island").accessibilityAddTraits(.isButton)
        case .compact(.music, _): CompactMusic(space: space)
        case .compact(.timer, _): CompactTimer()
        case .expanded(.music): ExpandedMusic(space: space)
        case .expanded(.timer): ExpandedTimer()
        case .shortcuts: Shortcuts()
        case .notice: NoticeCard()
        }
    }
}

// MARK: Music

struct Cover: View {
    @Environment(Island.self) private var island
    var radius: CGFloat

    var body: some View {
        ZStack {
            Color.white.opacity(0.14)
            if let image = island.music.artwork {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "music.note").foregroundStyle(.white.opacity(0.7))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Shows where the music comes from: Spotify, Safari, …
private struct AppBadge: View {
    let app: String?

    var body: some View {
        if let app, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
                .shadow(color: .black.opacity(0.5), radius: 2).accessibilityHidden(true)
        }
    }
}

/// The cover, blown up and blurred until only its colours are left.
private struct Backdrop: View {
    let image: NSImage?

    var body: some View {
        GeometryReader { space in
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
                    .frame(width: space.size.width, height: space.size.height)
                    .scaleEffect(1.3).blur(radius: 34, opaque: true).saturation(1.35)
                    .overlay { LinearGradient(colors: [.black.opacity(0.35), .black.opacity(0.62)], startPoint: .top, endPoint: .bottom) }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// The little sound bars. They move while music plays, but don't measure the sound.
struct SoundBars: View {
    var isPlaying: Bool
    var color: Color
    var height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 15, paused: !isPlaying || reduceMotion)) { time in
            let now = time.date.timeIntervalSinceReferenceDate
            HStack(spacing: height * 0.13) {
                ForEach(0..<6, id: \.self) { index in
                    let shape: Double = [0.5, 0.8, 1, 0.75, 0.55, 0.4][index]
                    let phase: Double = now * (5 + Double(index) * 1.3) + Double(index) * 2.1
                    let level = CGFloat(shape * (isPlaying ? 0.55 + 0.45 * sin(phase) : 0.2))
                    Capsule().fill(color).frame(width: height * 0.15, height: max(height * 0.15, height * level))
                }
            }
            .frame(height: height)
        }
        .accessibilityHidden(true)
    }
}

private struct CompactMusic: View {
    let space: Namespace.ID
    @Environment(Island.self) private var island

    var body: some View {
        let height = island.cutout.height, music = island.music
        HStack {
            Cover(radius: 6).matchedGeometryEffect(id: "cover", in: space).frame(width: height - 10, height: height - 10).padding(.leading, island.cutout.isReal ? 8 : 6)
            Spacer()
            SoundBars(isPlaying: music.track?.isPlaying == true, color: music.tint, height: height * 0.46)
                .matchedGeometryEffect(id: "bars", in: space).padding(.trailing, 9)
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement()
        .accessibilityLabel("\(music.track?.title ?? ""), \(music.track?.artist ?? "")")
        .accessibilityAddTraits(.isButton)
    }
}

private struct ExpandedMusic: View {
    let space: Namespace.ID
    @Environment(Island.self) private var island
    @State private var dragged: Double?

    init(space: Namespace.ID) { self.space = space }

    var body: some View {
        let music = island.music, track = music.track
        VStack(spacing: 12) {
            Button { island.openPlayer() } label: {
                HStack(spacing: 14) {
                    Cover(radius: 13).matchedGeometryEffect(id: "cover", in: space).frame(width: 62, height: 62)
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
                        .overlay(alignment: .bottomTrailing) { AppBadge(app: music.app).offset(x: 6, y: 5) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track?.title ?? "").font(.system(size: 16, weight: .semibold))
                        Text(track?.artist ?? "").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.65))
                    }
                    .lineLimit(1)
                    .id(track?.title)
                    .transition(.blurReplace)
                    Spacer(minLength: 8)
                    SoundBars(isPlaying: track?.isPlaying == true, color: music.tint, height: 20)
                        .matchedGeometryEffect(id: "bars", in: space)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens \(music.appName ?? "the player")")

            if music.isBlocked {
                Button("Allow Cay to control \(music.player?.name ?? "your player")…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).underline()
                .frame(maxHeight: .infinity)
            } else {
                TimelineView(.periodic(from: .now, by: 0.5)) { time in
                    let length = track?.length ?? 0
                    let position = dragged.map { $0 * length } ?? music.position(at: time.date)
                    HStack(spacing: 8) {
                        Text(Clock.text(position)).frame(width: 40, alignment: .leading)
                        ProgressLine(fraction: length > 0 ? position / length : 0, dragged: $dragged) { music.send(.seek($0 * length)) }
                        Text("−" + Clock.text(length - position)).frame(width: 40, alignment: .trailing)
                    }
                    .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.6))
                }
                HStack(spacing: 28) {
                    PlayerButton(symbol: "backward.fill", label: "Previous", size: 20) { music.send(.previous) }
                    PlayerButton(symbol: track?.isPlaying == true ? "pause.fill" : "play.fill", label: track?.isPlaying == true ? "Pause" : "Play", size: 20, isMain: true) {
                        music.send(.playPause)
                    }
                    PlayerButton(symbol: "forward.fill", label: "Next", size: 20) { music.send(.next) }
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, island.cutout.isReal ? 8 : 18).padding(.bottom, 12)
        .animation(.smooth(duration: 0.35), value: track?.title)
    }
}

private struct PlayerButton: View {
    let symbol: String, label: String, size: CGFloat
    let action: () -> Void
    let isMain: Bool
    @State private var isHovered = false

    init(symbol: String, label: String, size: CGFloat, isMain: Bool = false, action: @escaping () -> Void) {
        (self.symbol, self.label, self.size, self.isMain, self.action) = (symbol, label, size, isMain, action)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).contentTransition(.symbolEffect(.replace))
                .foregroundStyle(isMain ? .black : .white)
                .frame(width: isMain ? 46 : 52, height: isMain ? 46 : 40)
                .background(.white.opacity(isMain ? (isHovered ? 1 : 0.92) : isHovered ? 0.14 : 0), in: .capsule).contentShape(.capsule)
        }
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .buttonStyle(PressStyle()).accessibilityLabel(label)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.86 : 1).opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

private struct ProgressLine: View {
    let fraction: Double
    @Binding var dragged: Double?
    let commit: (Double) -> Void

    var body: some View {
        GeometryReader { space in
            let height: CGFloat = dragged == nil ? 6 : 10
            Capsule().fill(.white.opacity(0.18))
                .overlay(alignment: .leading) {
                    Rectangle().fill(.white.opacity(dragged == nil ? 0.85 : 1)).frame(width: space.size.width * min(1, max(0, fraction)))
                }
                .clipShape(.capsule)
                .frame(height: height)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { dragged = min(1, max(0, $0.location.x / space.size.width)) }
                    .onEnded { _ in
                        if let dragged { commit(dragged) }
                        dragged = nil
                    })
        }
        .frame(height: 16)
        .animation(.spring(duration: 0.2), value: dragged == nil)
        .accessibilityElement().accessibilityLabel("Position").accessibilityValue("\(Int(fraction * 100)) percent")
    }
}

// MARK: Timer

private struct CompactTimer: View {
    @Environment(Island.self) private var island

    var body: some View {
        HStack {
            Image(systemName: "timer").font(.system(size: 13, weight: .semibold)).padding(.leading, 10)
            Spacer()
            TimelineView(.periodic(from: .now, by: 0.25)) { time in
                Text(Clock.text(island.timer?.left(at: time.date) ?? 0, roundUp: true))
                    .font(.system(size: 12, weight: .semibold)).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
            }
            .frame(width: 44, alignment: .trailing).padding(.trailing, 8)
        }
        .frame(maxHeight: .infinity)
        .foregroundStyle(.orange)
    }
}

private struct ExpandedTimer: View {
    @Environment(Island.self) private var island

    var body: some View {
        HStack(spacing: 10) {
            if island.isRinging {
                RoundButton(symbol: "arrow.clockwise", label: "Repeat", color: .orange) { island.startTimer(island.timerLength) }
            } else {
                RoundButton(symbol: island.timer?.isPaused == true ? "play.fill" : "pause.fill", label: island.timer?.isPaused == true ? "Resume" : "Pause", color: .orange) {
                    island.pauseTimer()
                }
            }
            RoundButton(symbol: "xmark", label: island.isRinging ? "Stop" : "Cancel", color: .white) { island.stopTimer() }
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Timer").font(.system(size: 13, weight: .medium))
                TimelineView(.periodic(from: .now, by: 0.25)) { time in
                    Text(Clock.text(island.timer?.left(at: time.date) ?? 0, roundUp: true)).font(.system(size: 32, weight: .light)).monospacedDigit()
                }
            }
            .foregroundStyle(.orange)
        }
        .padding(.horizontal, 16).frame(maxHeight: .infinity)
    }
}

private struct RoundButton: View {
    let symbol: String, label: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(color)
                .frame(width: 44, height: 44).background(color.opacity(0.25), in: .circle).contentShape(.circle)
        }
        .buttonStyle(PressStyle()).accessibilityLabel(label)
    }
}

/// A second activity, reduced to a circle.
private struct Bubble: View {
    @Environment(Island.self) private var island
    let activity: Activity

    var body: some View {
        switch activity {
        case .music:
            Cover(radius: 20).padding(4)
        case .timer:
            TimelineView(.periodic(from: .now, by: 1)) { time in
                Circle().trim(from: 0, to: island.timer?.fraction(at: time.date) ?? 0)
                    .stroke(.orange, style: StrokeStyle(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))
                    .background { Circle().stroke(.orange.opacity(0.25), lineWidth: 2.5) }
                    .padding(6)
            }
            .accessibilityElement().accessibilityLabel("Timer").accessibilityAddTraits(.isButton)
        }
    }
}

// MARK: Nothing going on

private struct Shortcuts: View {
    @Environment(Island.self) private var island
    @State private var picksTimer = false

    init() {}

    var body: some View {
        HStack(spacing: 8) {
            if picksTimer {
                ForEach([1, 5, 10, 25], id: \.self) { minutes in
                    Button {
                        island.startTimer(Double(minutes) * 60)
                        island.collapse()
                    } label: {
                        VStack(spacing: -1) {
                            Text("\(minutes)").font(.system(size: 17, weight: .semibold, design: .rounded))
                            Text("min").font(.system(size: 9, weight: .medium)).opacity(0.75)
                        }
                        .foregroundStyle(.orange).frame(width: 46, height: 46).background(.orange.opacity(0.22), in: .circle).contentShape(.circle)
                    }
                    .buttonStyle(PressStyle()).accessibilityLabel("\(minutes) minute timer")
                }
                Spacer(minLength: 0)
                IconButton(symbol: "xmark", label: "Back", color: .white) { picksTimer = false }
            } else {
                TimelineView(.everyMinute) { time in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(time.date, format: .dateTime.hour().minute()).font(.system(size: 24, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(time.date, format: .dateTime.weekday(.wide).day().month(.abbreviated)).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                    }
                    .lineLimit(1).fixedSize()
                }
                .padding(.leading, 8)
                Spacer(minLength: 0)
                IconButton(symbol: "magnifyingglass", label: "Search", color: .white) { island.openSpotlight() }
                IconButton(symbol: "apple.intelligence", label: "Siri", color: .white) { island.openSiri() }
                IconButton(symbol: "timer", label: "Timer", color: .orange) { picksTimer = true }
            }
        }
        .padding(.horizontal, 13).frame(maxHeight: .infinity)
        .animation(.spring(duration: 0.3), value: picksTimer)
    }
}

/// A round button that lights up under the pointer.
private struct IconButton: View {
    let symbol: String, label: String
    let color: Color
    let action: () -> Void
    @State private var isHovered = false

    init(symbol: String, label: String, color: Color, action: @escaping () -> Void) {
        (self.symbol, self.label, self.color, self.action) = (symbol, label, color, action)
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(color)
                .frame(width: 46, height: 46).background(color.opacity(isHovered ? 0.3 : 0.16), in: .circle).contentShape(.circle)
        }
        .buttonStyle(PressStyle()).onHover { isHovered = $0 }.help(label).accessibilityLabel(label)
        .animation(.easeOut(duration: 0.15), value: isHovered)
    }
}

// MARK: Notifications

private struct NoticeCard: View {
    @Environment(Island.self) private var island

    var body: some View {
        if let notice = island.notice {
            HStack(spacing: 12) {
                AppIcon(name: notice.app).frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(notice.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(island.moreNotices > 0 ? "+\(island.moreNotices) more" : notice.app)
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.5)).lineLimit(1).fixedSize()
                    }
                    Text(notice.body).font(.system(size: 13)).foregroundStyle(.white.opacity(0.78)).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.leading, 15).padding(.trailing, 20).frame(maxHeight: .infinity)
            .id(notice.id).transition(.blurReplace).animation(.smooth(duration: 0.3), value: notice.id)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
        }
    }
}

/// Finds an app's icon by the name shown on its notifications.
struct AppIcon: View {
    let name: String

    var body: some View {
        if let image = Self.icon(for: name) {
            Image(nsImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: "bell.badge.fill").font(.system(size: 20)).frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.white.opacity(0.16), in: .rect(cornerRadius: 11, style: .continuous))
        }
    }

    private static var found: [String: NSImage] = [:]

    static func url(for name: String) -> URL? {
        if let running = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == name && $0.bundleURL != nil }) { return running.bundleURL }
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications", "/System/Library/CoreServices"]
        return folders.map { URL(filePath: $0).appending(path: name + ".app") }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func icon(for name: String) -> NSImage? {
        if let known = found[name] { return known }
        guard let url = url(for: name) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        found[name] = image
        return image
    }
}
