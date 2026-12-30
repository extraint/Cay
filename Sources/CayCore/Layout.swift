#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// The camera area at the top of the screen, or a stand-in for it on Macs without a notch.
public struct Cutout: Equatable, Sendable {
    public var width: CGFloat
    public var height: CGFloat
    public var isReal: Bool

    public init(width: CGFloat, height: CGFloat, isReal: Bool) {
        self.width = width
        self.height = height
        self.isReal = isReal
    }

    /// A floating pill that fits inside the menu bar.
    public static func floating(menuBar: CGFloat) -> Cutout {
        Cutout(width: 88, height: min(30, max(22, menuBar - 4)), isReal: false)
    }

    /// Space above the island. A real notch touches the edge of the screen.
    public var gap: CGFloat { isReal ? 0 : 2 }
}

public enum Activity: Equatable, Sendable { case music, timer }

public enum Stage: Hashable, Sendable {
    case idle
    /// One activity around the cutout, and maybe a second one in a circle beside it.
    case compact(Activity, second: Activity?)
    case expanded(Activity)
    /// Search and Siri, shown when nothing else is going on.
    case shortcuts
    /// A notification that just came in.
    case notice

    public var isLarge: Bool {
        switch self {
        case .idle, .compact: false
        case .expanded, .shortcuts, .notice: true
        }
    }
}

public struct IslandLayout: Equatable, Sendable {
    public let cutout: Cutout
    public init(_ cutout: Cutout) { self.cutout = cutout }

    public static let bubbleSpacing: CGFloat = 6
    /// Room for the shadow of a large island.
    public static let shadow: CGFloat = 28

    /// How far the island curves outwards where it meets the edge of the screen, as a real notch does.
    public func flare(_ stage: Stage) -> CGFloat {
        guard cutout.isReal else { return 0 }
        switch stage {
        case .idle: return 0
        case .compact: return 6
        case .expanded, .shortcuts, .notice: return 12
        }
    }

    /// Content of a large island starts below a real notch, because nothing can be seen behind it.
    public var topInset: CGFloat { cutout.isReal ? cutout.height : 0 }

    public func wing(_ activity: Activity) -> CGFloat {
        activity == .music ? cutout.height + 6 : 52
    }

    public func size(_ stage: Stage) -> CGSize {
        switch stage {
        case .idle:
            return CGSize(width: cutout.width, height: cutout.height)
        case .compact(let activity, _):
            return CGSize(width: cutout.width + wing(activity) * 2, height: cutout.height)
        case .expanded(.music):
            return CGSize(width: max(340, cutout.width + 100), height: topInset + (cutout.isReal ? 172 : 182))
        case .expanded(.timer):
            return CGSize(width: max(320, cutout.width + 90), height: topInset + 78)
        case .shortcuts:
            return CGSize(width: max(330, cutout.width + 90), height: topInset + 72)
        case .notice:
            return CGSize(width: max(370, cutout.width + 110), height: topInset + 80)
        }
    }

    public func cornerRadius(_ stage: Stage) -> CGFloat {
        switch stage {
        case .idle, .compact: return cutout.isReal ? 10 : cutout.height / 2
        case .expanded(.music): return 40
        case .notice: return 32
        case .expanded(.timer), .shortcuts: return cutout.isReal ? 28 : size(stage).height / 2
        }
    }

    /// The window around the island. It stays centred, so a circle on one side needs room on both.
    public func window(_ stage: Stage) -> CGSize {
        var size = size(stage)
        size.width += flare(stage) * 2
        if case .compact(_, .some) = stage { size.width += (Self.bubbleSpacing + cutout.height) * 2 }
        size.height += cutout.gap
        if stage.isLarge {
            size.width += Self.shadow * 2
            size.height += Self.shadow
        }
        return size
    }

    /// Big enough for every stage.
    public var largest: CGSize {
        let all: [Stage] = [.compact(.music, second: .timer), .compact(.timer, second: .music), .expanded(.music), .notice]
        return all.map(window).reduce(.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
    }
}
