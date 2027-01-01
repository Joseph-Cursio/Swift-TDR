/// Everything `td-review pr` reports (RP-1, RP-2, RP-3), for the tier that ran.
public struct MatrixReport: Hashable, Sendable, Codable {
    public var header: ClassificationHeader
    public var tier: Tier
    public var headline: MatrixHeadline
    /// Sorted by key (NFR-1).
    public var rows: [MatrixRow]
    public var arms: [ArmResult]
    public var repetition: RepetitionProtocol
    public var controls: [DeterminismControl]
    /// The classification's changed paths (IN-6).
    public var changedPaths: [ChangedPath]
    /// The classification's changed files outside the package (E137).
    public var outsidePaths: [String]
    /// RP-1 disclosure lines: the classification's, then the run's.
    public var disclosures: [String]
    /// Those of ``disclosures`` that every ordinary run has, which the shortened provenance leaves out (E136).
    public var routineDisclosures: Set<String> = []
    public var warnings: [String]
    /// E134: that the base isn't where the branch started, so others' changes read as its own. It changes how to read
    /// every finding, so the report opens with it; the JSON lists it first among the warnings.
    public var baseWarnings: [String]
    /// The findings engine's report (§7.6–§7.8, TQ-1); `nil` when it did not run.
    public var findings: FindingsReport?
    /// CL-7's hunks and WL-1's links; `nil` when the findings engine did not run.
    public var linkage: LinkageReport?
    /// CF-3: the resolved configuration and where each value came from (E58); `nil` when the
    /// caller resolved none (tests).
    public var config: ConfigReport?
    /// CF-2, E128: what the pull request does to the known-flaky list, which ``warnings`` name; `nil` when the
    /// caller loaded no configuration (tests).
    public var knownFlakyChange: KnownFlakyChange?
    /// NFR-1, NFR-15, SM-8 (E94): the run's timing, a separate block the renderers print last;
    /// `nil` when nothing was measured (a report built outside the pipeline). It is the only
    /// part of a report that differs between two runs of the same commits.
    public var timing: RunTiming?

    public init(
        header: ClassificationHeader,
        tier: Tier,
        headline: MatrixHeadline,
        rows: [MatrixRow],
        arms: [ArmResult],
        repetition: RepetitionProtocol,
        controls: [DeterminismControl],
        changedPaths: [ChangedPath],
        disclosures: [String],
        warnings: [String],
        baseWarnings: [String] = [],
        outsidePaths: [String] = []
    ) {
        self.header = header
        self.tier = tier
        self.headline = headline
        self.rows = rows
        self.arms = arms
        self.repetition = repetition
        self.controls = controls
        self.changedPaths = changedPaths
        self.outsidePaths = outsidePaths
        self.disclosures = disclosures
        self.warnings = warnings
        self.baseWarnings = baseWarnings
        findings = nil
        linkage = nil
        config = nil
        knownFlakyChange = nil
        timing = nil
    }
}
