// Prints how notification banners look to the Accessibility API.
import AppKit
import ApplicationServices

print("trusted", AXIsProcessTrusted())
let center = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first!
let app = AXUIElementCreateApplication(center.processIdentifier)
func get(_ e: AXUIElement, _ n: String) -> AnyObject? { var v: CFTypeRef?; AXUIElementCopyAttributeValue(e, n as CFString, &v); return v }
let start = Date()
func dump(_ e: AXUIElement, _ depth: Int) {
    var names: CFArray?; AXUIElementCopyAttributeNames(e, &names)
    var line = String(repeating: "  ", count: depth)
    for n in (names as? [String] ?? []) where !["AXChildren", "AXParent", "AXWindow", "AXTopLevelUIElement", "AXChildrenInNavigationOrder", "AXFrame", "AXVisibleChildren"].contains(n) {
        if let v = get(e, n) { let s = "\(v)".replacingOccurrences(of: "\n", with: "⏎"); if !s.isEmpty { line += "\(n)=\(s.prefix(110)) | " } }
    }
    var actions: CFArray?; AXUIElementCopyActionNames(e, &actions)
    line += "ACTIONS \(((actions as? [String]) ?? []).map { $0.replacingOccurrences(of: "\n", with: "⏎") })"
    print(line)
    for c in get(e, "AXChildren") as? [AXUIElement] ?? [] { dump(c, depth + 1) }
}
var observer: AXObserver?
AXObserverCreate(center.processIdentifier, { _, e, name, _ in
    print(String(format: "%.2f", Date().timeIntervalSince(start)), "EVENT", name, get(e, "AXSubrole") ?? "-", get(e, "AXRole") ?? "-")
}, &observer)
for n in ["AXWindowCreated", "AXCreated", "AXLayoutChanged", "AXUIElementDestroyed", "AXFocusedWindowChanged", "AXValueChanged", "AXAnnouncementRequested"] {
    print("observe", n, AXObserverAddNotification(observer!, app, n as CFString, nil).rawValue)
}
CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer!), .defaultMode)
func post(_ body: String) {
    let p = Process(); p.executableURL = URL(filePath: "/usr/bin/osascript")
    p.arguments = ["-e", "display notification \"\(body)\" with title \"Ana\" subtitle \"Group chat\""]; try! p.run(); p.waitUntilExit()
    print(String(format: "%.2f", Date().timeIntervalSince(start)), "posted", body, p.terminationStatus)
}
func shot(_ n: String) { let p = Process(); p.executableURL = URL(filePath: "/usr/sbin/screencapture"); p.arguments = ["-x", "shots/\(n).png"]; try? p.run(); p.waitUntilExit() }
func windows() -> [AXUIElement] { get(app, "AXWindows") as? [AXUIElement] ?? [] }
print("--- before"); windows().forEach { dump($0, 0) }
post("First message, line one\\nline two")
RunLoop.current.run(until: Date() + 2); print("--- first"); windows().forEach { dump($0, 0) }; shot("one")
post("Second message"); RunLoop.current.run(until: Date() + 2); print("--- second"); windows().forEach { dump($0, 0) }; shot("two")
RunLoop.current.run(until: Date() + 8); print("--- after"); windows().forEach { dump($0, 0) }; shot("after")
