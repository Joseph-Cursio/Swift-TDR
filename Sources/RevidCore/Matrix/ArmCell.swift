/// One cell of a matrix row.
public struct ArmCell: Hashable, Sendable, Codable {
    public var arm: Arm
    public var cell: CellResult

    public init(arm: Arm, cell: CellResult) {
        self.arm = arm
        self.cell = cell
    }
}
