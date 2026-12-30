import AppKit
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
    private lazy var reader = NoticeReader(island)
    private var window: IslandWindow?
    private var settings: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = IslandWindow(island) { [weak self] in self?.showSettings() }
        island.music.start()
        reader.start()
        if !UserDefaults.standard.bool(forKey: "hasLaunched") {
            UserDefaults.standard.set(true, forKey: "hasLaunched")
            showSettings()
        }
        // For screenshots: `open Cay.app --args -preview 20 -timer 300 -expanded NO -notice YES`
        let seconds = UserDefaults.standard.double(forKey: "preview"), timer = UserDefaults.standard.double(forKey: "timer")
        if timer > 0 { island.startTimer(timer) }
        if seconds > 0 { island.preview(seconds: seconds) }
        if UserDefaults.standard.string(forKey: "expanded") == "NO" { island.collapse() }
        if UserDefaults.standard.bool(forKey: "notice") { island.previewNotice() }
    }

    func applicationWillTerminate(_ notification: Notification) { island.music.stop() }

    /// Opening Cay again is the way back to its settings, since it has no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    private func showSettings() {
        if settings == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(reader: reader).environment(island)))
            new.title = "Cay"
            new.styleMask = [.titled, .closable, .fullSizeContentView]
            new.titlebarAppearsTransparent = true
            new.titleVisibility = .hidden
            new.isMovableByWindowBackground = true
            new.isReleasedWhenClosed = false
            new.layoutIfNeeded()
            new.center()
            settings = new
        }
        NSApp.activate()
        settings?.makeKeyAndOrderFront(nil)
    }
}
