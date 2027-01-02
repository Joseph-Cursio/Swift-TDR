/// The findings engine's report-level output (FI-10, RP-2, TQ-1, NZ-1, NO-4, E47).
public struct FindingsReport: Hashable, Sendable, Codable {
    /// FI-10's k after the gate (E41); `nil` under B1, when the head build failed (E100) or when nothing was
    /// compared (E153).
    public var changed: Int?
    /// E100: R11's own build failed, as the headline states it first; `nil` otherwise. The findings
    /// path's renderers read it from here, beside ``changed``.
    public var headBroken: HeadBuildFailure?
    /// E153: no test could be compared, and why; `nil` otherwise. Read as ``headBroken`` is.
    public var nothingCompared: NothingCompared?
    /// FI-10's n: every test row once.
    public var total: Int
    /// k by primary level, display order, zeros omitted.
    public var changedByLevel: [LevelCount]
    /// Test rows by primary level, flagged levels only (RP-2).
    public var levelCounts: [LevelCount]
    /// Rows whose primary is U1.
    public var held: Int
    /// Held rows on lossy channels: "passed-or-skipped".
    public var heldPassedOrSkipped: Int
    /// Neutral primaries other than U1 (U4, U9, M1, M2s).
    public var otherNeutral: Int
    /// New or modified rows in TQ-1's discriminate bucket (N1, N6, M3, M5, M10), as TQ-6 counts them.
    public var discriminating: Int
    /// TQ-6: which of the table and the hunk view leads, and why.
    public var lead: LeadOrder
    public var testQuality: TestQualityBlock
    public var groups: [FindingGroup]
    public var runFindings: [RunFinding]
    public var disabled: [DisabledRule]
    /// Randomised Support-affected rows whose S4 was excluded (§12.6).
    public var s4Excluded: Int
    /// Dropped or silenced rows whose R10 cell is HARNESS-INCOMPATIBLE and whose test target is gone
    /// at head (SW-9; the head declares no test module of that name and no row of it has a head key),
    /// so H1, not an X-rule, judges them. A package-level drift makes every R10 cell
    /// HARNESS-INCOMPATIBLE without deleting a target, and a target kept with every test removed is not
    /// deleted either: neither is counted (E100).
    public var removedTargetRows: Int
    /// The rule table's fingerprint (RP-1): SHA-256 of its catalogue, first 12 hex digits.
    public var tableFingerprint: String
    /// CF-2 (E60): what the known-flaky list did.
    public var knownFlaky: KnownFlakyOutcome
    /// E126: the tests that fail on the new code, as the headline names them.
    public var headFailures: HeadFailures
    /// E129: the tests the pull request deletes or silences, as the headline names them.
    public var removedTests: [RemovedTest]
    /// E125: the shared test code and test data the pull request changes, as the headline names it.
    public var supportFiles: [SupportFileChange]

    public init(
        headline: FindingsHeadline,
        testQuality: TestQualityBlock,
        groups: [FindingGroup],
        runFindings: [RunFinding],
        disabled: [DisabledRule],
        headBroken: HeadBuildFailure? = nil,
        nothingCompared: NothingCompared? = nil
    ) {
        changed = headline.changed
        self.headBroken = headBroken
        self.nothingCompared = nothingCompared
        total = headline.total
        changedByLevel = headline.changedByLevel
        levelCounts = headline.levelCounts
        held = headline.held
        heldPassedOrSkipped = headline.heldPassedOrSkipped
        otherNeutral = headline.otherNeutral
        discriminating = headline.discriminating
        // E100: `changed == nil` no longer implies B1, so the placeholder takes the flags themselves.
        lead = LeadOrder(
            rows: [], baseBroken: headline.baseBroken, headBroken: headline.headBroken,
            nothingCompared: headline.nothingCompared
        )
        self.testQuality = testQuality
        self.groups = groups
        self.runFindings = runFindings
        self.disabled = disabled
        s4Excluded = headline.s4Excluded
        removedTargetRows = 0
        tableFingerprint = ""
        knownFlaky = KnownFlakyOutcome()
        headFailures = HeadFailures()
        removedTests = []
        supportFiles = []
    }
}
