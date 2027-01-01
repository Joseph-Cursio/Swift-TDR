/// A rule the gate stopped on a row, the cells that stopped it, and the level it would take (E37).
public struct StoppedRuleResult: Hashable, Sendable {
    public var rule: ResolvedRule
    /// Sorted.
    public var cells: [StopCell]
    public var level: VerdictLevel

    public init(rule: ResolvedRule, cells: [StopCell], level: VerdictLevel) {
        self.rule = rule
        self.cells = Array(Set(cells)).sorted()
        self.level = level
    }
}
