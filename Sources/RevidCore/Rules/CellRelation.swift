/// A relation between two red cells of one pattern (U4, U5).
public struct CellRelation: Hashable, Sendable {
    public var lhs: CellSlot
    public var rhs: CellSlot
    public var kind: RedKindRelation

    public init(_ lhs: CellSlot, _ rhs: CellSlot, _ kind: RedKindRelation) {
        self.lhs = lhs
        self.rhs = rhs
        self.kind = kind
    }
}
