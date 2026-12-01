import RevidCore

/// What the pipeline carries from one arm to the next.
struct ArmContext {
    var scratch: String
    var analysis: SwiftRevisionAnalysis
    var streamVersion: String
    var toolchain: String
    var request: MatrixRequest
    var runners: [Arm: SwiftArmRunner] = [:]
    /// One workspace per production revision (SW-8).
    var workspaces: [Revision: SwiftWorkspace] = [:]
    var exports: [Revision: ExportReport] = [:]
    var results: [Arm: ArmResult] = [:]
    /// Cells repair or the overlay gave, per arm (EX-3, EX-4).
    var preassigned: [Arm: [TestRunResult]] = [:]
    var plans: [Arm: OverlayPlan] = [:]
    /// EX-2: each hybrid's selection.
    var selections: [Arm: TestSelection] = [:]
    var disclosures: [String] = []

    init(
        scratch: String,
        analysis: SwiftRevisionAnalysis,
        streamVersion: String,
        toolchain: String,
        request: MatrixRequest
    ) {
        self.scratch = scratch
        self.analysis = analysis
        self.streamVersion = streamVersion
        self.toolchain = toolchain
        self.request = request
    }

    func commit(_ revision: Revision) -> String {
        revision == .base ? request.selection.base : request.selection.head
    }

    /// The keys of the cells repair or the overlay gave in `arm`.
    func preassignedKeys(_ arm: Arm) -> Set<TestKey> {
        Set((preassigned[arm] ?? []).map(\.key))
    }
}
