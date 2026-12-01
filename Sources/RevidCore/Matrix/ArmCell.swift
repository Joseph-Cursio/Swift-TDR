/// One cell of a matrix row.
public struct ArmCell: Hashable, Sendable, Codable {
    public var arm: Arm
    public var cell: CellResult
    /// EX-6: a pure arm's cell comes from the selection run when the row is compared with a
    /// hybrid cell.
    public var run: CellRun
    /// The full run's cell when ``run`` is the selection and the two read differently.
    public var fullRunCell: CellResult?

    public init(arm: Arm, cell: CellResult, run: CellRun = .full, fullRunCell: CellResult? = nil) {
        self.arm = arm
        self.cell = cell
        self.run = run
        self.fullRunCell = fullRunCell
    }
}
