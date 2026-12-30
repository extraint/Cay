import AppKit
import CayCore
import SwiftUI

/// Keeps the island at the top of the screen, above the menu bar, in a window no bigger than the island itself,
/// so that everything around it stays clickable.
@MainActor final class IslandWindow {
    private let island: Island
    private let panel: Panel
    private let hosting: IslandHost
    private var shrink: Task<Void, Never>?
    private var monitors: [Any] = []

    init(_ island: Island, openSettings: @escaping () -> Void) {
        self.island = island
        panel = Panel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        hosting = IslandHost(rootView: AnyView(EmptyView()))
        hosting.island = island
        hosting.openSettings = openSettings
        hosting.sizingOptions = []
        hosting.safeAreaRegions = []
        hosting.rootView = AnyView(IslandView { [weak self] in self?.update() }.environment(island))

        panel.isFloatingPanel = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.contentView = Container(hosting)

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.measure() }
        }
        // A click anywhere else closes the large island.
        if let outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak island] _ in
            MainActor.assumeIsolated { island?.collapse() }
        }) { monitors.append(outside) }
        measure()
    }

    var frame: CGRect { panel.frame }

    func close() {
        shrink?.cancel()
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        panel.close()
    }

    private var screen: NSScreen? { NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first }

    private func measure() {
        guard let screen else { return }
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            island.cutout = Cutout(width: right.minX - left.maxX, height: screen.safeAreaInsets.top, isReal: true)
        } else if UserDefaults.standard.bool(forKey: "pretendNotch") {
            // For screenshots on Macs without one, at the size of a 14-inch MacBook Pro's.
            island.cutout = Cutout(width: 185, height: 32, isReal: true)
        } else {
            island.cutout = .floating(menuBar: screen.frame.maxY - screen.visibleFrame.maxY)
        }
        // Without a notch, stay out of full-screen games and films.
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if island.cutout.isReal { panel.collectionBehavior.insert(.fullScreenAuxiliary) }
        hosting.setFrameSize(island.layout.largest)
        panel.setFrame(frame(for: island.layout.window(island.stage)), display: true)
        update()
    }

    private func frame(for size: CGSize) -> CGRect {
        guard let area = screen?.frame else { return .zero }
        return CGRect(x: (area.midX - size.width / 2).rounded(), y: area.maxY - size.height, width: size.width, height: size.height)
    }

    /// Grows at once, but shrinks only after the animation.
    private func update() {
        let target = frame(for: island.layout.window(island.stage))
        panel.setFrame(panel.frame.union(target).insetBy(dx: -8, dy: 0), display: true)
        if island.isVisible { panel.orderFrontRegardless() }
        shrink?.cancel()
        shrink = Task {
            try? await Task.sleep(for: .milliseconds(550))
            if Task.isCancelled { return }
            panel.setFrame(target, display: true)
            if !island.isVisible { panel.orderOut(nil) }
        }
    }
}

/// What the window's size depends on.
struct WindowState: Equatable {
    let stage: Stage
    let isVisible: Bool
    @MainActor init(_ island: Island) {
        stage = island.stage
        isVisible = island.isVisible
    }
}

private final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    /// Normal windows get pushed below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Holds the island by its top centre while the window changes size around it. The view inside never moves, so nothing jumps.
private final class Container: NSView {
    private let content: NSView

    init(_ content: NSView) {
        self.content = content
        super.init(frame: .zero)
        wantsLayer = true
        addSubview(content)
    }

    required init?(coder: NSCoder) { nil }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        place()
    }

    override func layout() {
        super.layout()
        place()
    }

    private func place() {
        content.setFrameOrigin(NSPoint(x: (bounds.width - content.frame.width) / 2, y: bounds.height - content.frame.height))
    }
}

/// Adds what SwiftUI can't do in a window that never becomes active: first clicks, the menu and swiping.
final class IslandHost: NSHostingView<AnyView> {
    weak var island: Island?
    var openSettings: () -> Void = {}
    private var swiped: CGFloat = 0
    private var hasHidden = false

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event) } else { super.mouseDown(with: event) }
    }

    override func rightMouseDown(with event: NSEvent) { NSMenu.popUpContextMenu(makeMenu(), with: event, for: self) }

    override func scrollWheel(with event: NSEvent) {
        if event.phase == .began {
            swiped = 0
            hasHidden = false
        }
        guard event.phase != [], !hasHidden, abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return }
        swiped += event.scrollingDeltaX
        if abs(swiped) > 50, island?.stage == .notice {
            hasHidden = true
            island?.dismissNotice()
        } else if abs(swiped) > 50, let current = island?.current {
            hasHidden = true
            island?.hide(current)
        }
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        guard let island else { return menu }
        if let current = island.current {
            menu.addItem(ActionItem("Hide") { island.hide(current) })
            menu.addItem(.separator())
        }
        let timers = NSMenu()
        for minutes in [1, 3, 5, 10, 15, 25, 45, 60] {
            timers.addItem(ActionItem(minutes == 1 ? "1 Minute" : "\(minutes) Minutes") { island.startTimer(Double(minutes) * 60) })
        }
        menu.addItem(submenu("Start Timer", timers))
        let looks = NSMenu()
        for look in Look.allCases {
            let item = ActionItem(look.name) { island.look = look }
            item.state = island.look == look ? .on : .off
            looks.addItem(item)
        }
        menu.addItem(submenu("Look", looks))
        menu.addItem(.separator())
        menu.addItem(ActionItem("Settings…", openSettings))
        menu.addItem(ActionItem("Quit Cay") { NSApp.terminate(nil) })
        return menu
    }

    private func submenu(_ title: String, _ menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }
}

final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, _ run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(choose), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError("Not used") }
    @objc func choose() { run() }
}
