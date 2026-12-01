/// The findings engine's report-level output (FI-10, RP-2, TQ-1, NZ-1, NO-4, E47).
public struct FindingsReport: Hashable, Sendable, Codable {
    /// FI-10's k after the gate (E41); `nil` under B1.
    public var changed: Int?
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
    /// New or modified rows in TQ-1's discriminate bucket (N1, M3, M5, M10), as TQ-6 counts them.
    public var discriminating: Int
    /// TQ-6: which of the table and the hunk view leads, and why.
    public var lead: LeadOrder
    public var testQuality: TestQualityBlock
    public var groups: [FindingGroup]
    public var runFindings: [RunFinding]
    public var disabled: [DisabledRule]
    /// Randomised Support-affected rows whose S4 was excluded (§12.6).
    public var s4Excluded: Int
    /// Dropped or silenced rows whose R10 cell is HARNESS-INCOMPATIBLE: their test target is gone
    /// at head (SW-9), so H1, not an X-rule, judges them.
    public var removedTargetRows: Int
    /// The rule table's fingerprint (RP-1): SHA-256 of its catalogue, first 12 hex digits.
    public var tableFingerprint: String
    /// CF-2 (E60): what the known-flaky list did.
    public var knownFlaky: KnownFlakyOutcome

    public init(
        headline: FindingsHeadline,
        testQuality: TestQualityBlock,
        groups: [FindingGroup],
        runFindings: [RunFinding],
        disabled: [DisabledRule]
    ) {
        changed = headline.changed
        total = headline.total
        changedByLevel = headline.changedByLevel
        levelCounts = headline.levelCounts
        held = headline.held
        heldPassedOrSkipped = headline.heldPassedOrSkipped
        otherNeutral = headline.otherNeutral
        discriminating = headline.discriminating
        lead = LeadOrder(rows: [], baseBroken: headline.changed == nil)
        self.testQuality = testQuality
        self.groups = groups
        self.runFindings = runFindings
        self.disabled = disabled
        s4Excluded = headline.s4Excluded
        removedTargetRows = 0
        tableFingerprint = ""
        knownFlaky = KnownFlakyOutcome()
    }
}
