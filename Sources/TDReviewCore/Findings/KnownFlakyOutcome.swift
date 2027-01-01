/// CF-2 (E60): what the known-flaky list did in one run, for the provenance (RP-1).
public struct KnownFlakyOutcome: Hashable, Sendable, Codable {
    /// Tests listed in the configuration.
    public var listed: Int
    /// Listed rows whose change of outcome became a note and left FI-10's k.
    public var demoted: Int
    /// Listed keys no row has, sorted: a typo, or a test the PR removed long ago.
    public var unmatched: [String]
    /// E128: the demoted tests whose finding would be suspicious or above, the most serious first.
    public var quieted: [QuietedTest] = []

    /// A listed test, the finding its note stands in for, and how often its cells ran alike.
    public struct QuietedTest: Hashable, Sendable, Codable {
        public var key: TestKey
        /// `U2 Regression`.
        public var finding: String
        /// The fewest and the most runs that agree on one of the finding's cells (``ArmCell/runs``).
        public var fewestRuns: Int
        public var mostRuns: Int
    }

    public init(listed: Int = 0, demoted: Int = 0, unmatched: [String] = []) {
        self.listed = listed
        self.demoted = demoted
        self.unmatched = unmatched
    }
}
