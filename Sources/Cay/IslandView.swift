import CayCore
import SwiftUI

struct IslandView: View {
    /// Called when the window has to change size.
    private let resize: () -> Void
    @Environment(Island.self) private var island
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    init(resize: @escaping () -> Void = {}) { self.resize = resize }

    var body: some View {
        let stage = island.stage, layout = island.layout, size = layout.size(stage)
        let shape = outline(layout.cornerRadius(stage))
        ZStack(alignment: .top) {
            content(stage)
                .padding(.top, isLarge(stage) ? layout.topInset : 0)
                .frame(width: size.width, height: size.height)
                .id(stage)
                .transition(AnyTransition.opacity.combined(with: .scale(scale: 0.94)))
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .background { Surface(look: island.look, shape: shape, isMoving: isMoving && !reduceMotion) }
        .contentShape(shape)
        .onTapGesture { if !island.isExpanded { island.expand() } }
        .overlay(alignment: .trailing) {
            if case .compact(_, let second?) = stage {
                Bubble(activity: second)
                    .frame(width: layout.cutout.height, height: layout.cutout.height)
                    .background { Surface(look: island.look, shape: AnyShape(Circle()), isMoving: isMoving && !reduceMotion) }
                    .contentShape(Circle())
                    .onTapGesture { island.expand(second) }
                    .offset(x: IslandLayout.bubbleSpacing + layout.cutout.height)
                    .transition(AnyTransition.scale.combined(with: .opacity))
            }
        }
        .scaleEffect(isHovered && !isLarge(stage) && !layout.cutout.isReal && !reduceMotion ? 1.05 : 1, anchor: .top)
        .onHover { isHovered = $0 }
        .padding(.top, layout.cutout.gap)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.42, bounce: 0.22), value: stage)
        .animation(.spring(duration: 0.25), value: isHovered)
        .opacity(island.isVisible ? 1 : 0)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .onChange(of: WindowState(island)) { resize() }
    }

    private var isMoving: Bool { island.isRinging || island.music.track?.isPlaying == true || island.stage == .shortcuts }

    private func isLarge(_ stage: Stage) -> Bool {
        switch stage {
        case .idle, .compact: false
        case .expanded, .shortcuts: true
        }
    }

    /// Hangs from the edge of the screen on Macs with a notch, floats on the others.
    private func outline(_ radius: CGFloat) -> AnyShape {
        island.cutout.isReal ? AnyShape(UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous))
                             : AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    @ViewBuilder private func content(_ stage: Stage) -> some View {
        switch stage {
        case .idle: Color.clear.accessibilityElement().accessibilityLabel("Dynamic Island").accessibilityAddTraits(.isButton)
        case .compact(.music, _): CompactMusic()
        case .compact(.timer, _): CompactTimer()
        case .expanded(.music): ExpandedMusic()
        case .expanded(.timer): ExpandedTimer()
        case .shortcuts: Shortcuts()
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
    @Environment(Island.self) private var island

    var body: some View {
        let height = island.cutout.height, music = island.music
        HStack {
            Cover(radius: 5).frame(width: height - 10, height: height - 10).padding(.leading, island.cutout.isReal ? 8 : 6)
            Spacer()
            SoundBars(isPlaying: music.track?.isPlaying == true, color: music.tint, height: height * 0.46).padding(.trailing, 9)
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement()
        .accessibilityLabel("\(music.track?.title ?? ""), \(music.track?.artist ?? "")")
        .accessibilityAddTraits(.isButton)
    }
}

private struct ExpandedMusic: View {
    @Environment(Island.self) private var island
    @State private var dragged: Double?

    var body: some View {
        let music = island.music, track = music.track
        VStack(spacing: 10) {
            Button { island.openPlayer() } label: {
                HStack(spacing: 12) {
                    Cover(radius: 9).frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(track?.title ?? "").font(.system(size: 14, weight: .semibold))
                        Text(track?.artist ?? "").font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
                    }
                    .lineLimit(1)
                    Spacer(minLength: 8)
                    SoundBars(isPlaying: track?.isPlaying == true, color: music.tint, height: 16)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens \(music.player?.name ?? "the player")")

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
                HStack(spacing: 44) {
                    PlayerButton(symbol: "backward.fill", label: "Previous", size: 19) { music.send(.previous) }
                    PlayerButton(symbol: track?.isPlaying == true ? "pause.fill" : "play.fill", label: track?.isPlaying == true ? "Pause" : "Play", size: 27) {
                        music.send(.playPause)
                    }
                    PlayerButton(symbol: "forward.fill", label: "Next", size: 19) { music.send(.next) }
                }
            }
        }
        .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 10)
    }
}

private struct PlayerButton: View {
    let symbol: String, label: String, size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: size)).contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 36).contentShape(.rect)
        }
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
                    Rectangle().fill(.white.opacity(dragged == nil ? 0.6 : 1)).frame(width: space.size.width * min(1, max(0, fraction)))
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

    var body: some View {
        HStack(spacing: 8) {
            shortcut("Search", "magnifyingglass") { island.openSpotlight() }
            shortcut("Siri", "apple.intelligence") { island.openSiri() }
        }
        .padding(10)
    }

    private func shortcut(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol).font(.system(size: 13, weight: .medium))
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.14), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
    }
}
