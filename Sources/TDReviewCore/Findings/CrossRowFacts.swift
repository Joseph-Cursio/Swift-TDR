/// The facts about a row that come from other rows (E46): pass 1 leaves them empty.
public struct CrossRowFacts: Hashable, Sendable {
    /// X1r: the replacement rows and split partners that share a hunk; `nil` reads X1.
    public var replacement: FindingLinks?
    /// The escalation conditions that hold for this row, with the text that explains each.
    public var escalations: [EscalationCondition: String]
    /// X3: the hunks the R10 diagnostics name; `nil` when none were recorded.
    public var diagnosticHunks: [HunkID]?
    /// X6 (E155): the head no longer has the removed test's target.
    public var targetIsRemoved = false
    /// X1 (E140): the new tests that share a hunk with a dropped one and pass with the change and without it, sorted.
    public var unprovenTests: [TestKey] = []
    /// X2 (E142): the tests that may check now what this one did, and that pass on the new code, sorted.
    public var mayBeReplacedBy: [TestKey] = []
    /// X2 (E142): the tests that may run this one's unchanged body now, and that pass on the new code, sorted.
    public var mayRunIn: [TestKey] = []
    /// N3 (E142): the removed tests that read X2 and that this one may replace, sorted.
    public var mayReplace: [TestKey] = []

    public init(
        replacement: FindingLinks? = nil,
        escalations: [EscalationCondition: String] = [:],
        diagnosticHunks: [HunkID]? = nil
    ) {
        self.replacement = replacement
        self.escalations = escalations
        self.diagnosticHunks = diagnosticHunks
    }

    /// Pass 1: replacement false, no escalation.
    public static let empty = Self()

    /// The level `spec` takes on this row.
    public func level(of spec: RuleSpec) -> VerdictLevel {
        raised(spec)?.level ?? spec.level
    }

    /// The first of `spec`'s escalations whose condition holds.
    func raised(_ spec: RuleSpec) -> Escalation? {
        spec.escalations.first { escalations[$0.condition] != nil }
    }
}
