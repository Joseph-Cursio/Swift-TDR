/// One §7.7 rule as data (E34): its level, texts, scope, cell pattern, facts and requirements.
public struct RuleSpec: Hashable, Sendable {
    public var id: RuleID
    public var level: VerdictLevel
    /// The first whose condition holds raises the level and says why.
    public var escalations: [Escalation]
    /// N4 and M9 read `pending` inside commit-review timelines (§6.7); documented only.
    public var pendingInCommitReview: Bool
    public var text: RuleText
    public var scope: RuleScope
    public var pattern: RowPattern
    public var facts: [FactConstraint]
    /// Requirements of every alternative, sorted.
    public var requires: [Requirement]
    public var bucket: TestQualityBucket?
    /// NZ-1's decisive cell.
    public var groupSlot: CellSlot?
    /// M2: the title carries the edit's detail, e.g. "(looser)".
    public var titleDetail: Bool
    /// E127: P and `any` take a known issue that reads as a pass. False where another rule judges it.
    public var knownIssueAsPass: Bool
    /// E133: this rule is not recorded on a row that the named rule matches.
    public var yieldsTo: RuleID?
    /// §7.7's Cells (or Condition) text, verbatim, for the rule document.
    public var prdCells: String

    public init(_ id: RuleID, _ level: VerdictLevel, _ text: RuleText, scope: RuleScope, pattern: RowPattern) {
        self.id = id
        self.level = level
        escalations = []
        pendingInCommitReview = false
        self.text = text
        self.scope = scope
        self.pattern = pattern
        facts = []
        requires = []
        bucket = nil
        groupSlot = nil
        titleDetail = false
        knownIssueAsPass = true
        yieldsTo = nil
        prdCells = ""
    }

    public func when(_ facts: FactConstraint...) -> Self {
        var copy = self
        copy.facts += facts
        return copy
    }

    public func requiring(_ requirements: Requirement...) -> Self {
        var copy = self
        copy.requires = Array(Set(requires + requirements)).sorted()
        return copy
    }

    public func bucket(_ bucket: TestQualityBucket) -> Self {
        var copy = self
        copy.bucket = bucket
        return copy
    }

    public func grouped(by slot: CellSlot) -> Self {
        var copy = self
        copy.groupSlot = slot
        return copy
    }

    public func escalating(_ condition: EscalationCondition, to level: VerdictLevel) -> Self {
        var copy = self
        copy.escalations.append(Escalation(condition, to: level))
        return copy
    }

    public func pendingInCommitReview(_ pending: Bool) -> Self {
        var copy = self
        copy.pendingInCommitReview = pending
        return copy
    }

    public func withTitleDetail() -> Self {
        var copy = self
        copy.titleDetail = true
        return copy
    }

    /// E127: a known issue on this rule's cells belongs to another rule (U10, N3, N6 or N7).
    public func withoutKnownIssues() -> Self {
        var copy = self
        copy.knownIssueAsPass = false
        return copy
    }

    /// E133: on a row that `rule` matches, `rule` is recorded in place of this one. A stopped `rule` is not recorded.
    public func yielding(to rule: RuleID) -> Self {
        var copy = self
        copy.yieldsTo = rule
        return copy
    }

    public func prd(_ cells: String) -> Self {
        var copy = self
        copy.prdCells = cells
        return copy
    }

    /// The most severe level the rule can take.
    public var maximumLevel: VerdictLevel {
        min(level, escalations.map(\.level).min() ?? level)
    }

    /// Every predicate the pattern uses.
    var predicates: [CellPredicate] {
        pattern.alternatives.flatMap { $0.cells.map(\.predicate) }
    }
}
