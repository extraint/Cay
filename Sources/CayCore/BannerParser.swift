import Foundation

/// A part of the screen as the Accessibility API describes it.
public struct ScreenElement: Sendable {
    public var role: String, subrole: String, identifier: String, label: String, value: String
    /// Where to find it again: the index of each child on the way.
    public var path: [Int]
    public var children: [ScreenElement]

    public init(role: String, subrole: String = "", identifier: String = "", label: String = "", value: String = "", path: [Int] = [], children: [ScreenElement] = []) {
        (self.role, self.subrole, self.identifier, self.label, self.value, self.path, self.children) = (role, subrole, identifier, label, value, path, children)
    }

    var all: [ScreenElement] { [self] + children.flatMap(\.all) }
}

/// Finds notifications among what Notification Center has on screen. Apple doesn't document how they are built, so this expects little.
public enum BannerParser {
    public struct Banner: Equatable, Sendable {
        public var app: String, title: String, body: String
        public var path: [Int]
        /// The same for as long as it is on screen.
        public var key: String
    }

    public static func banners(in root: ScreenElement) -> [Banner] {
        if root.subrole.hasPrefix("AXNotificationCenterBanner") || root.subrole.hasPrefix("AXNotificationCenterAlert") {
            return banner(root).map { [$0] } ?? []
        }
        return root.children.flatMap(banners)
    }

    private static func banner(_ element: ScreenElement) -> Banner? {
        let texts = element.all.filter { $0.role == "AXStaticText" && !$0.value.isEmpty }
        let named = { (name: String) in texts.first { $0.identifier == name }?.value }
        // Without names, they come in reading order.
        let isNamed = texts.contains { ["title", "body"].contains($0.identifier) }
        let title = named("title") ?? (isNamed ? nil : texts.first?.value)
        let subtitle = named("subtitle") ?? (!isNamed && texts.count > 2 ? texts[1].value : nil)
        let body = named("body") ?? (!isNamed && texts.count > 1 ? texts.last?.value : nil)
        guard let main = title ?? body else { return nil }
        // The label reads "Messages, Ana, Are you coming?".
        var app = element.label
        if let end = app.range(of: ", " + main) ?? app.range(of: ", ") { app = String(app[..<end.lowerBound]) }
        let flat = { (text: String) in text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        let shown = [title, subtitle].compactMap { $0 }.filter { !$0.isEmpty }.map(flat).joined(separator: " · ")
        return Banner(app: app.isEmpty ? main : flat(app), title: shown.isEmpty ? flat(app) : shown, body: flat(body ?? ""), path: element.path,
                      key: [element.identifier, app, title ?? "", subtitle ?? "", body ?? ""].joined(separator: "\u{1F}"))
    }
}

/// Tells new notifications from ones that were already there.
public struct BannerWatch: Sendable {
    private var seen: Set<String>?
    public init() {}

    public mutating func new(in banners: [BannerParser.Banner]) -> [BannerParser.Banner] {
        defer { seen = Set(banners.map(\.key)) }
        guard let seen else { return [] }
        let new = banners.filter { !seen.contains($0.key) }
        // Many at once means that Notification Center was opened, with everything from earlier.
        return new.count > 2 ? [] : new
    }
}
