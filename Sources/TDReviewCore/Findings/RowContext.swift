/// One row as the evaluator reads it (E36): its views of the read cells, the requirements it
/// meets, its edit kind and its cross-row facts.
public struct RowContext: Sendable {
    public var row: MatrixRow
    public var views: [Arm: CellView]
    public var satisfied: Set<Requirement>
    public var cross: CrossRowFacts
    /// EX-13: alternatives that read R00 or R01 are removed (E38).
    public var baseBroken: Bool

    public init(
        row: MatrixRow, views: [Arm: CellView], satisfied: Set<Requirement>, cross: CrossRowFacts, baseBroken: Bool
    ) {
        self.row = row
        self.views = views
        self.satisfied = satisfied
        self.cross = cross
        self.baseBroken = baseBroken
    }

    /// M1, M2, M2s: the row's edit kind.
    public var editKind: EditKind? {
        EditKind.of(row.changeClass, direction: row.facts.direction)
    }

    /// The view of `arm`; a cell the class does not read stops with its arm named.
    public func view(_ arm: Arm) -> CellView {
        views[arm] ?? .gated(.armNotRun("not read"))
    }
}
