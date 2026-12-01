/// EX-5: the cells of one row to rerun in fresh processes.
public struct RepeatRequest: Hashable, Sendable {
    public var row: TestKey
    /// Sorted.
    public var arms: [Arm]

    public init(row: TestKey, arms: [Arm]) {
        self.row = row
        self.arms = arms.sorted()
    }
}
