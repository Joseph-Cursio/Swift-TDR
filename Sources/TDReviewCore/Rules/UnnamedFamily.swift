/// FI-5: tuples whose D or declared cell no rule names, so the row reads Indeterminate. The
/// rule document publishes them for PRD review (E50).
public struct UnnamedFamily: Hashable, Sendable, Codable, Comparable {
    public var changeClass: ChangeClass
    /// The stopping cells, e.g. `R11 XFAIL`.
    public var cells: String
    public var tuples: Int

    public init(changeClass: ChangeClass, cells: String, tuples: Int) {
        self.changeClass = changeClass
        self.cells = cells
        self.tuples = tuples
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        let order = ChangeClass.allCases
        let left = order.firstIndex(of: lhs.changeClass) ?? 0
        let right = order.firstIndex(of: rhs.changeClass) ?? 0
        return (left, lhs.cells) < (right, rhs.cells)
    }
}
