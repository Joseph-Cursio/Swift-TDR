/// One cell of a matrix row.
public struct ArmCell: Hashable, Sendable, Codable {
    public var arm: Arm
    public var cell: CellResult
    /// EX-6: a pure arm's cell comes from the selection run when the row is compared with a
    /// hybrid cell.
    public var run: CellRun
    /// The full run's cell when ``run`` is the selection and the two read differently.
    public var fullRunCell: CellResult?
    /// EX-5: how many runs agree on ``cell``'s result, the first included; 1 when it wasn't repeated, or not every run
    /// says that the test passed or failed.
    public var runs = 1

    public init(arm: Arm, cell: CellResult, run: CellRun = .full, fullRunCell: CellResult? = nil) {
        self.arm = arm
        self.cell = cell
        self.run = run
        self.fullRunCell = fullRunCell
    }

    /// The cell with its later runs joined (EX-5). `asked` is how many there should be: one that gave no result
    /// isn't in `repeats`.
    public func joined(with repeats: [CellResult], asked: Int) -> Self {
        var copy = self
        copy.cell = RepetitionProtocol.combine(cell, repeats: repeats)
        let agree = repeats.count == asked && RepetitionProtocol.agree(cell, repeats: repeats)
        copy.runs = agree ? 1 + asked : 1
        return copy
    }
}
