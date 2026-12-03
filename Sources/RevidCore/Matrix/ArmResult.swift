/// One arm's run: its status, its tests' cells, how it ran and what it was built from (EX-1, EX-9,
/// EX-10, IN-2, RP-1).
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
    /// A bounded tail of the build log when the build failed (NO-2), reported once on the arm, not
    /// in its DNC(target) cells (E93).
    public var buildLog: String?
    /// The build's diagnostics when it failed, read from the whole log: the evidence of the
    /// arm's DNC cells (NO-2).
    public var buildDiagnostics: [IssueEvidence]
    /// Alone runs after a crash or hang, its own runs' and its selection runs' (EX-9, E101).
    public var isolatedReruns: Int
    /// CR1 (EX-9, E101): one record per run of the arm (its own, and each hybrid selection it reran,
    /// EX-6) with a crashed test process whose running tests were all examined, none crashing alone.
    public var unreproducedCrashes: [UnreproducedCrash]
    /// Sorted.
    public var warnings: [String]
    /// EX-2, EX-6: the selection this arm ran for a hybrid (a hybrid arm's own selection, or
    /// the selection a pure arm ran for its hybrid partner).
    public var selection: SelectionSummary?
    /// A pure arm's results of its selection run, sorted; a hybrid arm's results are ``tests``.
    public var selectionTests: [TestRunResult]
    /// EX-4: what load-failure repair did.
    public var repair: RepairReport?
    /// EX-3: how a hybrid arm's workspace was made.
    public var overlay: OverlaySummary?
    /// IN-2: the arm's synthetic tree key; absent until the pipeline keys the arm.
    public var key: ArmKey?
    /// EX-10, SW-9: the cutoff the production revision's dependencies resolved under, when it has no
    /// committed lock file; `nil` when the lock file pinned them.
    public var resolutionCutoff: String?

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
        unreproducedCrashes: [UnreproducedCrash] = [],
        warnings: [String] = [],
        selection: SelectionSummary? = nil,
        selectionTests: [TestRunResult] = [],
        repair: RepairReport? = nil,
        overlay: OverlaySummary? = nil,
        key: ArmKey? = nil,
        resolutionCutoff: String? = nil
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
        self.unreproducedCrashes = UnreproducedCrash.merged(unreproducedCrashes)
        self.warnings = warnings.sorted()
        self.selection = selection
        self.selectionTests = selectionTests.sorted(by: TestRunResult.precedes)
        self.repair = repair
        self.overlay = overlay
        self.key = key
        self.resolutionCutoff = resolutionCutoff
    }

    /// CR1 fired for this arm (E101): it has at least one ``unreproducedCrashes`` record.
    public var unreproducedCrash: Bool { !unreproducedCrashes.isEmpty }
}
