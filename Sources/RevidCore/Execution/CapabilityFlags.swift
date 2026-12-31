/// What a result channel can report (§11.2). A false flag disables the rules that depend on
/// it; it never makes them guess (NO-4).
public struct CapabilityFlags: Hashable, Sendable, Codable {
    /// Runtime skips are reported. False disables U6, U9, N5, X5.
    public var reportsSkipped: Bool
    /// Recorded known issues are reported. False disables U10, N6, N7.
    public var reportsExpectedFailure: Bool
    /// A known issue that did not reproduce is reported. False disables U7.
    public var reportsXPass: Bool
    /// One row per parameterised case (P2). False in v1: one row per parameterised test.
    public var caseIdentity: Bool
    public var excludeGranularity: ExcludeGranularity
    /// A failure's site relative to the test body can be told. False makes N1 fall back to N1i, and N6 to N7.
    public var assertionSite: Bool
    /// Issues carry stack frames. False makes WL-1 use static linkage only.
    public var stackFrames: Bool
    /// Tests share a process while running, so a crash takes its neighbours' results (EX-9).
    public var inProcessParallelism: Bool
    /// One test can be run alone in a fresh process. Without it a crash is UNATTRIBUTED.
    public var isolatedRun: Bool

    public init(
        reportsSkipped: Bool,
        reportsExpectedFailure: Bool,
        reportsXPass: Bool,
        caseIdentity: Bool,
        excludeGranularity: ExcludeGranularity,
        assertionSite: Bool,
        stackFrames: Bool,
        inProcessParallelism: Bool,
        isolatedRun: Bool
    ) {
        self.reportsSkipped = reportsSkipped
        self.reportsExpectedFailure = reportsExpectedFailure
        self.reportsXPass = reportsXPass
        self.caseIdentity = caseIdentity
        self.excludeGranularity = excludeGranularity
        self.assertionSite = assertionSite
        self.stackFrames = stackFrames
        self.inProcessParallelism = inProcessParallelism
        self.isolatedRun = isolatedRun
    }
}
