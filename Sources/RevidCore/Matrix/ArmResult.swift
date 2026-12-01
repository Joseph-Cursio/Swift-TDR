/// One arm's run: its status, its tests' cells and how it ran (EX-1, EX-9, EX-10, RP-1).
public struct ArmResult: Hashable, Sendable, Codable {
    public var arm: Arm
    public var status: ArmStatus
    /// Why the build failed or the arm is INFRA.
    public var statusDetail: String?
    /// Sorted (NFR-1).
    public var tests: [TestRunResult]
    /// The channels read, e.g. `swift-testing-event-stream 6.4 (in-process parallel)`.
    public var channels: [String]
    public var fingerprint: EnvironmentFingerprint
    /// A bounded tail of the build log when the build failed (NO-2).
    public var buildLog: String?
    /// The build's diagnostics when it failed, read from the whole log: the evidence of the
    /// arm's DNC cells (NO-2).
    public var buildDiagnostics: [IssueEvidence]
    /// Tests rerun one per process after a crash or hang (EX-9).
    public var isolatedReruns: Int
    /// A process crashed and no test crashed when run alone: CR1 (EX-9).
    public var unreproducedCrash: Bool
    /// Sorted.
    public var warnings: [String]

    public init(
        arm: Arm,
        status: ArmStatus,
        statusDetail: String? = nil,
        tests: [TestRunResult] = [],
        channels: [String] = [],
        fingerprint: EnvironmentFingerprint = EnvironmentFingerprint([:]),
        buildLog: String? = nil,
        buildDiagnostics: [IssueEvidence] = [],
        isolatedReruns: Int = 0,
        unreproducedCrash: Bool = false,
        warnings: [String] = []
    ) {
        self.arm = arm
        self.status = status
        self.statusDetail = statusDetail
        self.tests = tests.sorted(by: TestRunResult.precedes)
        self.channels = channels
        self.fingerprint = fingerprint
        self.buildLog = buildLog
        self.buildDiagnostics = buildDiagnostics
        self.isolatedReruns = isolatedReruns
        self.unreproducedCrash = unreproducedCrash
        self.warnings = warnings.sorted()
    }
}
