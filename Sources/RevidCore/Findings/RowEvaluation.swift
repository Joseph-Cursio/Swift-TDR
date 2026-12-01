/// Every rule's verdict on one row (E36).
public struct RowEvaluation: Hashable, Sendable {
    /// In ``RuleID`` order.
    public var matched: [MatchedRule]
    /// In ``RuleID`` order.
    public var stopped: [StoppedRuleResult]

    public init(matched: [MatchedRule], stopped: [StoppedRuleResult]) {
        self.matched = matched
        self.stopped = stopped
    }

    /// Whether `rule` matched.
    public func matches(_ rule: RuleID) -> Bool {
        matched.contains { $0.rule.id == rule }
    }
}
