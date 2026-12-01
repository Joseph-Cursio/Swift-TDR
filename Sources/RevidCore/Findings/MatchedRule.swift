/// A rule that matched a row, the alternative that matched, and its level (E36, E46).
public struct MatchedRule: Hashable, Sendable {
    public var rule: ResolvedRule
    public var alternative: ResolvedAlternative
    public var level: VerdictLevel

    public init(rule: ResolvedRule, alternative: ResolvedAlternative, level: VerdictLevel) {
        self.rule = rule
        self.alternative = alternative
        self.level = level
    }
}
