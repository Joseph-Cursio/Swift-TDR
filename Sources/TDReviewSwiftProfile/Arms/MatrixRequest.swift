import TDReviewCore

/// What `td-review pr` asks the pipeline for.
public struct MatrixRequest: Sendable {
    public var repository: GitRepository
    public var selection: RevisionSelection
    /// The package directory relative to the repository root; `""` for the root.
    public var packagePrefix: String
    public var tier: Tier
    public var settings: ArmSettings
    public var toolVersion: String
    /// CF-1, CF-3: the resolved configuration; its declarations shape the classification (E59)
    /// and its known-flaky list the findings (E60).
    public var config: ResolvedConfig?
    /// CL-2, SW-14: `--support-scope`; `callgraph` narrows Support-affected by context members.
    public var supportScope: SupportScope = .target
    /// NFR-15, SM-8 (E94): the monotonic clock the run's timing block is read from; tests inject one.
    public var clock: RunClock = .monotonic
    /// E156: called when a step of the run begins.
    public var onStep: (@Sendable (RunStep) -> Void)?

    public init(
        repository: GitRepository,
        selection: RevisionSelection,
        packagePrefix: String,
        tier: Tier,
        settings: ArmSettings,
        toolVersion: String
    ) {
        self.repository = repository
        self.selection = selection
        self.packagePrefix = packagePrefix
        self.tier = tier
        self.settings = settings
        self.toolVersion = toolVersion
        config = nil
    }
}
