/// One cell of a rule's pattern: a slot and what it must hold.
public struct CellConstraint: Hashable, Sendable {
    public var slot: CellSlot
    public var predicate: CellPredicate

    public init(_ slot: CellSlot, _ predicate: CellPredicate) {
        self.slot = slot
        self.predicate = predicate
    }
}
