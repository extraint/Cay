import Foundation

public struct Countdown: Equatable, Sendable {
    public let length: TimeInterval
    private var end: Date
    /// Seconds left when it was paused.
    private var pausedLeft: TimeInterval?

    public init(seconds: TimeInterval, now: Date = Date()) {
        length = seconds
        end = now.addingTimeInterval(seconds)
    }

    public var isPaused: Bool { pausedLeft != nil }
    public func left(at now: Date = Date()) -> TimeInterval { max(0, pausedLeft ?? end.timeIntervalSince(now)) }
    public func isDone(at now: Date = Date()) -> Bool { left(at: now) <= 0 }
    public func fraction(at now: Date = Date()) -> Double { length > 0 ? left(at: now) / length : 0 }

    public mutating func togglePause(now: Date = Date()) {
        if let left = pausedLeft {
            end = now.addingTimeInterval(left)
            pausedLeft = nil
        } else {
            pausedLeft = left(at: now)
        }
    }
}

public enum Clock {
    /// 4:05 or 1:02:03.
    public static func text(_ seconds: TimeInterval, roundUp: Bool = false) -> String {
        let total = Int((roundUp ? seconds.rounded(.up) : seconds.rounded(.down)).clamped(0, 359_999))
        let (hours, minutes, rest) = (total / 3600, total / 60 % 60, total % 60)
        let pad = { (number: Int) in number < 10 ? "0\(number)" : "\(number)" }
        return hours > 0 ? "\(hours):\(pad(minutes)):\(pad(rest))" : "\(minutes):\(pad(rest))"
    }
}

extension Double {
    func clamped(_ low: Double, _ high: Double) -> Double { isFinite ? Swift.min(high, Swift.max(low, self)) : low }
}
