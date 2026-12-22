/// A run-level finding (C2, C3, C4, CR1; E47). It never counts as a row.
public struct RunFinding: Hashable, Sendable, Codable {
    public var rule: RuleID
    public var level: VerdictLevel
    public var title: String
    public var whyFlagged: String
    public var whyBenign: String
    /// What the run showed, e.g. `R11: a test process crashed; 3 tests running in it were rerun alone, none
    /// crashed` (CR1, E101).
    public var evidence: String?
    /// The keys of the rows it rests on, sorted: one per row, so rows that share a key repeat it (E119).
    public var members: [TestKey]

    public init(spec: RuleSpec, evidence: String?, members: [TestKey] = []) {
        rule = spec.id
        level = spec.level
        title = spec.text.title
        whyFlagged = spec.text.whyFlagged
        whyBenign = spec.text.whyBenign
        self.evidence = evidence
        self.members = members.sorted()
    }

    /// `C3 Test-only PR (neutral)`, with its evidence when it has one.
    public var line: String {
        "\(rule.rawValue) \(title) (\(level.rawValue))" + (evidence.map { ": \($0)" } ?? "")
    }
}
