/// TQ-1's separate line: dropped and silenced tests, by the X-rule each matched.
public struct RemovedGuarantees: Hashable, Sendable, Codable {
    public var count: Int
    /// The X-rules present, in rule order.
    public var rules: [RuleID]
    /// Rows that matched no X-rule.
    public var indeterminate: Int

    public init(count: Int, rules: [RuleID], indeterminate: Int) {
        self.count = count
        self.rules = rules
        self.indeterminate = indeterminate
    }

    /// No dropped or silenced row (TQ-1 omits the segment).
    public var isEmpty: Bool {
        count == .zero
    }
}
