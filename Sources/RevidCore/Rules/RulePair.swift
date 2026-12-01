/// Two rules recorded on one row (FI-5's co-firing list).
public struct RulePair: Hashable, Sendable, Codable, Comparable {
    public var first: RuleID
    public var second: RuleID

    public init(_ lhs: RuleID, _ rhs: RuleID) {
        first = min(lhs, rhs)
        second = max(lhs, rhs)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.first, lhs.second) < (rhs.first, rhs.second)
    }
}
