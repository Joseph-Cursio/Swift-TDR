/// RP-2 items 1, 2 and 4 for the arms that ran: the broken base, the head's failed build, the
/// change-outcome count and the held count (EX-13, FI-10, E100), or that nothing was compared (E153).
public struct MatrixHeadline: Hashable, Sendable, Codable {
    /// B1 (EX-13): why the base is broken, or `nil`.
    public var baseBroken: String?
    /// E100: R11's own build failed, or `nil`. The report without findings prints it from here; once
    /// the findings engine ran, ``FindingsReport/headBroken`` is the one the renderers read.
    public var headBroken: HeadBuildFailure?
    /// E153: no test could be compared, and why, or `nil`. Read as ``headBroken`` is.
    public var nothingCompared: NothingCompared?
    /// FI-10's k: rows whose determinate outcome differs between old and new code. `nil` when
    /// the base is broken, the head build failed (E100) or nothing was compared (E153): no transition is counted then.
    public var changed: Int?
    /// FI-10's n: every test row once.
    public var total: Int
    /// Rows that passed on both old and new code.
    public var held: Int
    /// Held rows read from a lossy channel, where a skip or an expected failure reads as a pass
    /// (FI-10's "passed-or-skipped").
    public var heldPassedOrSkipped: Int

    public init(
        baseBroken: String?,
        changed: Int?,
        total: Int,
        held: Int,
        heldPassedOrSkipped: Int = 0,
        headBroken: HeadBuildFailure? = nil,
        nothingCompared: NothingCompared? = nil
    ) {
        self.baseBroken = baseBroken
        self.headBroken = headBroken
        self.nothingCompared = nothingCompared
        self.changed = changed
        self.total = total
        self.held = held
        self.heldPassedOrSkipped = heldPassedOrSkipped
    }
}
