/// RP-2 items 1, 2 and 4 for the arms that ran: the broken base, the change-outcome count and
/// the held count (EX-13, FI-10).
public struct MatrixHeadline: Hashable, Sendable, Codable {
    /// B1 (EX-13): why the base is broken, or `nil`.
    public var baseBroken: String?
    /// FI-10's k: rows whose determinate outcome differs between old and new code. `nil` when
    /// the base is broken: no transition is counted then.
    public var changed: Int?
    /// FI-10's n: every test row once.
    public var total: Int
    /// Rows that passed on both old and new code.
    public var held: Int
    /// Held rows read from a lossy channel, where a skip or an expected failure reads as a pass
    /// (FI-10's "passed-or-skipped").
    public var heldPassedOrSkipped: Int

    public init(baseBroken: String?, changed: Int?, total: Int, held: Int, heldPassedOrSkipped: Int = 0) {
        self.baseBroken = baseBroken
        self.changed = changed
        self.total = total
        self.held = held
        self.heldPassedOrSkipped = heldPassedOrSkipped
    }
}
