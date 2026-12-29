import AppKit
import ServiceManagement
import SwiftUI

@main enum Main {
    @MainActor static func main() {
        let app = NSApplication.shared, delegate = AppDelegate()
        app.delegate = delegate
        // The app keeps its delegate only weakly.
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    private let island = Island()
    private var window: IslandWindow?
    private var settings: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = IslandWindow(island) { [weak self] in self?.showSettings() }
        island.music.start()
        if !UserDefaults.standard.bool(forKey: "hasLaunched") {
            UserDefaults.standard.set(true, forKey: "hasLaunched")
            showSettings()
        }
        // For screenshots: `open Cay.app --args -preview 20 -timer 300 -expanded NO`
        let seconds = UserDefaults.standard.double(forKey: "preview"), timer = UserDefaults.standard.double(forKey: "timer")
        if timer > 0 { island.startTimer(timer) }
        if seconds > 0 { island.preview(seconds: seconds) }
        if UserDefaults.standard.string(forKey: "expanded") == "NO" { island.collapse() }
    }

    /// Opening Cay again is the way back to its settings, since it has no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    private func showSettings() {
        if settings == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: SettingsView().environment(island)))
            new.title = "Cay"
            new.styleMask = [.titled, .closable]
            new.isReleasedWhenClosed = false
            new.layoutIfNeeded()
            new.center()
            settings = new
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @Environment(Island.self) private var island
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        @Bindable var island = island
        Form {
            Section("Look") {
                HStack(spacing: 12) {
                    ForEach(Look.allCases) { look in LookButton(look: look, isChosen: island.look == look) { island.look = look } }
                }
                Button("Show Me") { island.preview() }
            }
            Section {
                Toggle("Open at login", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, on in
                        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch {
                            problem = error.localizedDescription
                            opensAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                if !island.cutout.isReal { Toggle("Show the island when nothing is happening", isOn: $island.showsWhenIdle) }
                if let problem { Text(problem).foregroundStyle(.red) }
            }
            Section("How to use it") {
                Text("Play something in Spotify or Apple Music. Click the island to open it, and click anywhere else to close it.")
                Text("Swipe sideways on it with two fingers to hide it. Control-click it to start a timer or quit.")
                Text("macOS will ask if Cay may control your music app. It needs that for the artwork and buttons.")
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct LookButton: View {
    let look: Look, isChosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.98, green: 0.72, blue: 0.5), Color(red: 0.3, green: 0.45, blue: 0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Surface(look: look, shape: AnyShape(Capsule())).frame(width: 92, height: 30)
                        .environment(\.colorScheme, .dark)
                }
                .frame(height: 72)
                .clipShape(.rect(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(isChosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: isChosen ? 3 : 1) }
                Text(look.name).fontWeight(isChosen ? .semibold : .regular)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
