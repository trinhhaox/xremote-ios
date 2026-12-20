import Foundation

/// Bounded, growing delays between attempts.
public struct ReconnectPolicy: Sendable {
    public static let delays: [TimeInterval] = [0.3, 1, 2, 4, 6, 8, 8, 8]
    public private(set) var attempt = 0

    public init() {}

    /// Delay before the next attempt, or nil when it is time to stop and tell the user.
    public mutating func nextDelay() -> TimeInterval? {
        guard attempt < Self.delays.count else { return nil }
        defer { attempt += 1 }
        return Self.delays[attempt]
    }

    public mutating func reset() { attempt = 0 }
}
