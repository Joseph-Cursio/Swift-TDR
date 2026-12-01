public extension PRReportDocument {
    /// One arm as it ran (RP-1, EX-3, EX-4, EX-6, EX-9, EX-10). Raw per-test results and build logs
    /// stay out: every test's cell is in its row.
    struct ArmEntry: Hashable, Sendable, Encodable {
        public var arm: Arm
        public var status: ArmStatus
        public var statusDetail: String?
        /// The result channels read, e.g. `swift-testing-stream`, `xunit`.
        public var channels: [String]
        /// EX-10's fingerprint fields, in the profile's order.
        public var fingerprint: [EnvironmentFingerprint.Field]
        public var testsRead: Int
        /// EX-9: tests rerun alone after a crash, timeout or unattributed process exit.
        public var isolatedReruns: Int
        /// CR1: a crash no isolated rerun reproduced.
        public var unreproducedCrash: Bool
        public var warnings: [String]
        public var buildDiagnostics: [IssueEvidence]
        public var selection: SelectionSummary?
        public var repair: RepairReport?
        public var overlay: OverlaySummary?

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
            selection = arm.selection
            repair = arm.repair
            overlay = arm.overlay
        }
    }
}
