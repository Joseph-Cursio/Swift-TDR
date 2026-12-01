/// What FI-5's enumeration found (E50).
public struct EnumerationReport: Hashable, Sendable, Codable {
    public var evaluations: Int
    /// Tuples that reach Z1, described; FI-5's committed set.
    public var z1Tuples: [String]
    public var unnamed: [UnnamedFamily]
    /// Pairs of rules recorded together on some row, gate-type findings excluded.
    public var coFiring: [RulePair]
    /// Broken invariants; empty when the table holds.
    public var violations: [String]

    public init(
        evaluations: Int, z1Tuples: [String], unnamed: [UnnamedFamily], coFiring: [RulePair], violations: [String]
    ) {
        self.evaluations = evaluations
        self.z1Tuples = z1Tuples
        self.unnamed = unnamed
        self.coFiring = coFiring
        self.violations = violations
    }
}
