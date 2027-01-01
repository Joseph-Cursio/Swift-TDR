/// Rules the run cannot evaluate, and why (NO-4, EX-1, RP-1). The header lists them.
public struct DisabledRule: Hashable, Sendable, Codable, Comparable {
    /// Why every rule that reads coverage is off.
    public static let noCoverage = "coverage not collected (M1)"

    /// Sorted.
    public var rules: [RuleID]
    /// Which rows: `all`, a framework, or a class list.
    public var scope: String
    public var reason: String

    public init(rules: [RuleID], scope: String, reason: String) {
        self.rules = Array(Set(rules)).sorted()
        self.scope = scope
        self.reason = reason
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.scope, lhs.rules.first ?? .gate) < (rhs.scope, rhs.rules.first ?? .gate)
    }
}
