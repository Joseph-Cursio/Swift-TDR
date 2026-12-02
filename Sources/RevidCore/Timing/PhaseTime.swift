/// NFR-15, SM-8 (E94): the wall seconds one phase of an arm took and how many times it ran: its
/// processes, swaps or builds.
public struct PhaseTime: Hashable, Sendable, Codable {
    public var seconds: Double
    /// How many processes, swaps or builds the phase ran.
    public var times: Int

    public init(seconds: Double = 0, times: Int = 0) {
        self.seconds = seconds
        self.times = times
    }

    /// Nothing ran in the phase.
    public var isEmpty: Bool { times == 0 && seconds == 0 }

    /// Adds `seconds` and `times` more runs.
    public mutating func add(_ seconds: Double, times: Int = 1) {
        self.seconds += max(0, seconds)
        self.times += times
    }

    public static func + (lhs: Self, rhs: Self) -> Self {
        Self(seconds: lhs.seconds + rhs.seconds, times: lhs.times + rhs.times)
    }

    public static func += (lhs: inout Self, rhs: Self) {
        lhs = lhs + rhs
    }
}
