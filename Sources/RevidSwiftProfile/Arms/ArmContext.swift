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
    /// SW-1's note: the swift-property-based pin each production revision's workspace resolved.
    var propertyBasedPins: [Revision: PropertyBasedPin] = [:]
    /// EX-10, SW-9: the resolution cutoff's outcome per production revision with no committed
    /// `Package.resolved`.
    var cutoffs: [Revision: CutoffOutcome] = [:]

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

    /// NFR-1, E89: the run's scratch scrub. Workspaces and runners apply it before a log is
    /// bounded; the pipeline applies it to every arm and row.
    var scrubber: RunPathScrubber { RunPathScrubber(scratch: scratch) }

    func commit(_ revision: Revision) -> String {
        revision == .base ? request.selection.base : request.selection.head
    }

    /// SW-8, SW-1's note: hosts `workspace` for its production revision once its pure build has
    /// run, with the swift-property-based pin that build resolved (read here so the pin cannot
    /// be missed when the workspace is registered).
    mutating func adoptPureWorkspace(_ workspace: SwiftWorkspace) {
        propertyBasedPins[workspace.production] = PropertyBasedPin.read(packageRoot: workspace.packageRoot)
        workspaces[workspace.production] = workspace
    }

    /// The keys of the cells repair or the overlay gave in `arm`.
    func preassignedKeys(_ arm: Arm) -> Set<TestKey> {
        Set((preassigned[arm] ?? []).map(\.key))
    }
}
