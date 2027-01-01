public extension PRReportDocument {
    /// One arm as it ran (RP-1, EX-3, EX-4, EX-6, EX-9, EX-10) and its IN-2 key. Raw per-test results
    /// stay out: every test's cell is in its row. A failed build's bounded log is here once (NO-2,
    /// E93), not in each of its DNC(target) cells.
    struct ArmEntry: Hashable, Sendable, Encodable {
        public var arm: Arm
        public var status: ArmStatus
        public var statusDetail: String?
        /// The result channels read, e.g. `swift-testing-stream`, `xunit`.
        public var channels: [String]
        /// EX-10's fingerprint fields, in the profile's order.
        public var fingerprint: [EnvironmentFingerprint.Field]
        public var testsRead: Int
        /// EX-9: alone runs after a crash, timeout or unattributed process exit (E101).
        public var isolatedReruns: Int
        /// CR1 (E101): a crashed test process whose running tests were all rerun alone or given an outcome
        /// in a smaller group, none crashing alone; its own run or its run of a hybrid's selection.
        public var unreproducedCrash: Bool
        public var warnings: [String]
        public var buildDiagnostics: [IssueEvidence]
        /// NO-2, E93: the tail of the build log when the build failed (``ArmResult/buildLog``).
        public var buildLog: String?
        /// EX-2, EX-6: a hybrid's own selection, or the selection a pure arm ran for its hybrid partner;
        /// absent for a pure arm that ran none, its own tree not rebuilt included (``SelectionRerun``, E92),
        /// whose cells for those rows still read `run: selection`, with the swap-back INFRA.
        public var selection: SelectionSummary?
        public var repair: RepairReport?
        public var overlay: OverlaySummary?
        /// IN-2: the arm's synthetic tree key, and the partition hashes it was built from: the
        /// production revision's production partition and the test revision's test partition.
        public var key: String?
        public var productionKey: String?
        public var testKey: String?
        /// EX-10, SW-9: the resolution cutoff of a production revision with no committed lock file.
        public var resolutionCutoff: String?

        init(_ arm: ArmResult) {
            self.arm = arm.arm
            status = arm.status
            statusDetail = arm.statusDetail
            channels = arm.channels
            fingerprint = arm.fingerprint.fields
            testsRead = arm.tests.count
            isolatedReruns = arm.isolatedReruns
            unreproducedCrash = arm.unreproducedCrash
            warnings = arm.warnings
            buildDiagnostics = arm.buildDiagnostics
            buildLog = arm.buildLog
            selection = arm.arm.isHybrid ? arm.selection : SelectionRerun(arm).ranSelection
            repair = arm.repair
            overlay = arm.overlay
            key = arm.key?.key
            productionKey = arm.key?.production
            testKey = arm.key?.test
            resolutionCutoff = arm.resolutionCutoff
        }
    }
}
