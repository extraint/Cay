import AppKit
import ApplicationServices
import CayCore
import Observation

/// Reads notifications from the pop-ups on screen, which needs the Accessibility permission. macOS has no official way to get them.
/// The text goes to the island and nowhere else.
@MainActor @Observable final class NoticeReader {
    private(set) var isTrusted = AXIsProcessTrusted()
    @ObservationIgnored private let island: Island
    @ObservationIgnored private var watch = BannerWatch()
    @ObservationIgnored private var loop: Task<Void, Never>?

    init(_ island: Island) { self.island = island }

    func start() {
        loop = Task {
            while !Task.isCancelled {
                let trusted = AXIsProcessTrusted()
                if trusted != isTrusted { isTrusted = trusted }
                if island.showsNotices, trusted {
                    await look()
                    try? await Task.sleep(for: .seconds(0.4))
                } else {
                    watch = BannerWatch()
                    try? await Task.sleep(for: .seconds(1.5))
                }
            }
        }
    }

    func askForPermission() {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    private func look() async {
        // It only runs once there has been a notification.
        guard let center = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
            _ = watch.new(in: [])
            return
        }
        let pid = center.processIdentifier
        let banners = await Task.detached(priority: .utility) { BannerParser.banners(in: Screen.read(pid)) }.value
        for banner in watch.new(in: banners) {
            island.show(Notice(app: banner.app, title: banner.title, body: banner.body)) { Self.open(banner, pid: pid) }
        }
    }

    /// Clicks the real notification, or opens the app if that is gone.
    private static func open(_ banner: BannerParser.Banner, pid: pid_t) {
        Task {
            let pressed = await Task.detached {
                guard let now = BannerParser.banners(in: Screen.read(pid)).first(where: { $0.key == banner.key }) else { return false }
                return Screen.press(now.path, pid)
            }.value
            if !pressed, let url = AppIcon.url(for: banner.app) { _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: .init()) }
        }
    }
}

/// Talks to the Accessibility API. Each question can take a moment, so not on the main thread.
private enum Screen {
    static func read(_ pid: pid_t) -> ScreenElement {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        var left = 400
        return ScreenElement(role: "AXApplication", children: children(app, "AXWindows").enumerated().map { read($1, [$0], &left) })
    }

    static func press(_ path: [Int], _ pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        var list = children(app, "AXWindows"), element: AXUIElement?
        for index in path {
            guard list.indices.contains(index) else { return false }
            element = list[index]
            list = children(list[index], "AXChildren")
        }
        guard let element else { return false }
        return AXUIElementPerformAction(element, "AXPress" as CFString) == .success
    }

    private static func read(_ element: AXUIElement, _ path: [Int], _ left: inout Int) -> ScreenElement {
        left -= 1
        var values: CFArray?
        let names = ["AXRole", "AXSubrole", "AXIdentifier", "AXDescription", "AXValue"]
        AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &values)
        // Missing ones come back as error values, not text.
        let texts = (values as? [Any] ?? []).map { $0 as? String ?? "" }
        let text = { (index: Int) in texts.indices.contains(index) ? texts[index] : "" }
        var result = ScreenElement(role: text(0), subrole: text(1), identifier: text(2), label: text(3), value: text(4), path: path)
        if left > 0, path.count < 14 {
            for (index, child) in children(element, "AXChildren").enumerated() { result.children.append(read(child, path + [index], &left)) }
        }
        return result
    }

    private static func children(_ element: AXUIElement, _ name: String) -> [AXUIElement] {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return value as? [AXUIElement] ?? []
    }
}
