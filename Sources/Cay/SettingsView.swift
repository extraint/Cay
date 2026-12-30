import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    let reader: NoticeReader
    @Environment(Island.self) private var island
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    init(reader: NoticeReader) { self.reader = reader }

    var body: some View {
        @Bindable var island = island
        VStack(spacing: 0) {
            Hero()
            Form {
                Section {
                    HStack(spacing: 12) {
                        ForEach(Look.allCases) { look in LookButton(look: look, isChosen: island.look == look) { island.look = look } }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    Toggle(isOn: $island.showsNotices) {
                        Text("Show notifications in the island")
                        Text("Messages, Discord and every other app that shows pop-ups.")
                    }
                    if island.showsNotices {
                        if !reader.isTrusted {
                            LabeledContent {
                                Button("Allow…") { reader.askForPermission() }.buttonStyle(.borderedProminent)
                            } label: {
                                Label("Cay needs Accessibility access", systemImage: "hand.raised.fill").foregroundStyle(.orange)
                                Text("It reads the pop-ups on your screen. Nothing is saved or sent anywhere. After an update, remove Cay from the list with − and allow it again.")
                            }
                        }
                        ForEach(island.noticeApps.keys.sorted(), id: \.self) { app in
                            Toggle(isOn: Binding { island.noticeApps[app] ?? true } set: { island.setShows(app, $0) }) {
                                HStack(spacing: 8) {
                                    AppIcon(name: app).frame(width: 20, height: 20)
                                    Text(app)
                                }
                            }
                        }
                    }
                }
                Section {
                    Toggle("Open at login", isOn: $opensAtLogin)
                        .onChange(of: opensAtLogin) { _, on in
                            guard on != (SMAppService.mainApp.status == .enabled) else { return }
                            do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {
                                problem = error.localizedDescription
                                opensAtLogin = SMAppService.mainApp.status == .enabled
                            }
                        }
                    if !island.cutout.isReal { Toggle("Show the island when nothing is happening", isOn: $island.showsWhenIdle) }
                    if let problem { Text(problem).foregroundStyle(.red) }
                }
                Section {
                    Tip(symbol: "cursorarrow.click", text: "Click the island to open it, and anywhere else to close it.")
                    Tip(symbol: "hand.draw", text: "Swipe sideways on it with two fingers to hide it.")
                    Tip(symbol: "contextualmenu.and.cursorarrow", text: "Control-click it for timers, looks and Quit.")
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 500, height: 680)
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.25), value: island.showsNotices)
    }
}

/// A little desktop with the island on it, in the chosen look.
private struct Hero: View {
    @Environment(Island.self) private var island

    init() {}

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: Island.sampleCover).resizable().frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Low Tide").font(.system(size: 14, weight: .semibold))
                    Text("Cay").font(.system(size: 12)).opacity(0.65)
                }
                Spacer()
                SoundBars(isPlaying: true, color: .pink, height: 18)
            }
            .padding(.horizontal, 16).frame(width: 270, height: 66)
            .background { Surface(look: island.look, shape: RoundedRectangle(cornerRadius: 28, style: .continuous), isMoving: true, hasShadow: true) }
            .foregroundStyle(.white)
            HStack(spacing: 10) {
                Button("Try Music", systemImage: "music.note") { island.preview() }
                Button("Try a Message", systemImage: "message.fill") { island.previewNotice() }
            }
            .buttonStyle(.glass).controlSize(.large)
        }
        .padding(.top, 24)
        .frame(maxWidth: .infinity).frame(height: 188)
        .background { Wallpaper() }
        .environment(\.colorScheme, .dark)
    }
}

/// A sunset over the sea.
private struct Wallpaper: View {
    var body: some View {
        MeshGradient(width: 3, height: 3, points: [[0, 0], [0.5, 0], [1, 0], [0, 0.5], [0.6, 0.45], [1, 0.5], [0, 1], [0.5, 1], [1, 1]], colors: [
            Color(red: 0.16, green: 0.2, blue: 0.5), Color(red: 0.4, green: 0.28, blue: 0.62), Color(red: 0.2, green: 0.24, blue: 0.56),
            Color(red: 0.86, green: 0.42, blue: 0.5), Color(red: 1, green: 0.66, blue: 0.42), Color(red: 0.8, green: 0.4, blue: 0.58),
            Color(red: 0.1, green: 0.42, blue: 0.62), Color(red: 0.16, green: 0.55, blue: 0.7), Color(red: 0.08, green: 0.3, blue: 0.55),
        ])
    }
}

private struct Tip: View {
    let symbol: String, text: String

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: symbol).foregroundStyle(.tint) }
    }
}

private struct LookButton: View {
    let look: Look, isChosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Surface(look: look, shape: Capsule()).frame(width: 92, height: 30).environment(\.colorScheme, .dark)
                    .frame(maxWidth: .infinity).frame(height: 66)
                    .background { Wallpaper() }
                    .clipShape(.rect(cornerRadius: 12, style: .continuous))
                    .padding(3)
                    .overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(isChosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2.5) }
                Text(look.name).fontWeight(isChosen ? .semibold : .regular)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
