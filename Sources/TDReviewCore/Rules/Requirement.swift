/// What a rule or one of its alternatives needs to be evaluated at all (NO-4, §11.2, E40).
/// A missing requirement disables it: it neither matches nor stops.
public enum Requirement: String, Hashable, Sendable, Codable, Comparable {
    // Capability flags (§11.2).
    case reportsSkipped = "reports-skipped"
    case reportsExpectedFailure = "reports-expected-failure"
    case reportsXPass = "reports-xpass"
    case assertionSite = "assertion-site"
    /// The row draws no random inputs (S4 and S5, §12.6).
    case notRandomised = "not-randomised"
    // Run inputs.
    case linkage
    case moduleReach = "module-reach"
    case aggregateCoverage = "aggregate-coverage"
    case perTestCoverage = "per-test-coverage"

    /// The capability flags of §11.2.
    public static let capabilities: [Self] = [.reportsSkipped, .reportsExpectedFailure, .reportsXPass, .assertionSite]

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
