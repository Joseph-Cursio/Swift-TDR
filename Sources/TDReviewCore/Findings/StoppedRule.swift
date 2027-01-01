/// A rule the gate stopped on a row (§6.7, E37), and the cells that stopped it.
public struct StoppedRule: Hashable, Sendable, Codable, Comparable {
    public var rule: RuleID
    /// Sorted by arm.
    public var cells: [Arm]

    public init(rule: RuleID, cells: [Arm]) {
        self.rule = rule
        self.cells = Array(Set(cells)).sorted()
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rule < rhs.rule
    }
}
