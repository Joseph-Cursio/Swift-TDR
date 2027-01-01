import TDReviewCore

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
    /// NFR-15, SM-8 (E94): each arm's phases, booked as they run; read only into the report's
    /// separate timing block (NFR-1).
    var timing: [Arm: ArmTiming] = [:]
    /// EX-10, E102: the run's one locale reading, shared by every arm's fingerprint; read nothing
    /// until the pipeline sets it.
    var locale: LocaleReading = .notConfigured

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
    /// bounded; the pipeline applies it to every arm and row. It blanks `--pass-env`'s values too (E116).
    var scrubber: RunPathScrubber {
        let passed = request.settings.passedVariables
        return RunPathScrubber(scratch: scratch, redactions: SwiftBuildEnvironment.redactions(requested: passed))
    }

    /// E94: the request's monotonic clock.
    var clock: RunClock { request.clock }

    /// E94: changes `arm`'s timing.
    mutating func book(_ arm: Arm, _ change: (inout ArmTiming) -> Void) {
        var entry = timing[arm] ?? ArmTiming(arm: arm)
        change(&entry)
        timing[arm] = entry
    }

    /// E94: books the runner's test processes since it was last read to `arm`, as its own run or
    /// (a pure arm rerunning its partner's selection, EX-6) as its selection runs.
    mutating func bookTests(_ arm: Arm, runner: inout SwiftArmRunner, asSelection: Bool = false) {
        let processes = runner.takeTiming()
        book(arm) { $0.absorb(processes, asSelection: asSelection) }
    }

    /// EX-4: the first entry into `arm`'s test tree (``SwiftWorkspace/repair(_:)``), booked as its
    /// build (E94): the wall seconds, the build processes and the repair rounds.
    mutating func repair(_ arm: Arm, _ scope: RepairScope, workspace: inout SwiftWorkspace) -> WorkspaceState {
        _ = workspace.takeBuildTime()
        let start = clock.now()
        let state = workspace.repair(scope)
        let seconds = clock.elapsed(since: start)
        let processes = workspace.takeBuildTime()
        book(arm) { timing in
            timing.build.add(seconds, times: processes.times)
            timing.repairRounds += state.rounds.count
        }
        return state
    }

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
