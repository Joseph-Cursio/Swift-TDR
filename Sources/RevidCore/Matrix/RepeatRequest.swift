/// EX-5: the cells of one row to rerun in fresh processes.
public struct RepeatRequest: Hashable, Sendable {
    public var row: RowIdentity
    /// Sorted.
    public var arms: [Arm]

    public init(row: RowIdentity, arms: [Arm]) {
        self.row = row
        self.arms = arms.sorted()
    }
}
