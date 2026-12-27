import Model

/// Caller supplies monotonic foreground elapsed time; no wall clock or content
/// viewing history is stored. Restart the clock for each review attempt.
public struct ReviewClock: Sendable {
    private var accumulated: TimeIntervalValue = 0
    private var foregroundStart: TimeIntervalValue?
    public let protectionEnabled: Bool

    public init(protectionEnabled: Bool = true) {
        self.protectionEnabled = protectionEnabled
    }

    public mutating func enterForeground(at instant: TimeIntervalValue) {
        guard instant.isFinite, instant >= 0, foregroundStart == nil else { return }
        foregroundStart = instant
    }

    public mutating func leaveForeground(at instant: TimeIntervalValue) {
        guard let start = foregroundStart, instant.isFinite, instant >= start else { return }
        accumulated += instant - start
        foregroundStart = nil
    }

    public func permits(_ rating: Rating, at instant: TimeIntervalValue) -> Bool {
        guard rating == .good, protectionEnabled else { return true }
        guard instant.isFinite, instant >= 0 else { return false }
        let current = foregroundStart.map { max(0, instant - $0) } ?? 0
        return accumulated + current >= 15
    }
}

/// Monotonic seconds in a caller-selected time base.
public typealias TimeIntervalValue = Double
