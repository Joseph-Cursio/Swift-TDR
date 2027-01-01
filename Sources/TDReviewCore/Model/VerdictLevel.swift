/// The closed list of verdict levels (§6.7, FI-4), in display order.
///
/// `pending` exists only inside commit-review timelines and is deliberately
/// not a case here: it never appears at PR level.
public enum VerdictLevel: String, CaseIterable, Hashable, Sendable, Codable, Comparable {
    /// A guarantee that would now fail was removed or masked.
    case mostSuspicious = "most-suspicious"
    /// Evidence the change or the tests may be wrong.
    case suspicious
    /// Expected *if* the behaviour change is intended. Confirm the intent.
    case verify
    /// Worth a glance.
    case note
    /// Cannot compare. The reason is stated.
    case indeterminate
    /// Consistent with the change, but no evidence it can tell old from new. Never counted as expected.
    case uninformative
    /// Discriminating evidence for the change.
    case expected
    /// Nothing to report. Counted.
    case neutral

    /// A row is flagged when its primary finding is at any level other than `neutral` (§6.7).
    public var isFlagged: Bool { self != .neutral }

    /// Earlier in display order sorts first, so `min()` is the most severe level.
    /// FI-1's primary finding is the highest level: the minimum under this order.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.displayIndex < rhs.displayIndex
    }

    private var displayIndex: Int {
        // allCases is declared in display order, so the index always exists.
        Self.allCases.firstIndex(of: self) ?? Self.allCases.count
    }
}
