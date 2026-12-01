/// One alternative of a rule's pattern: every constraint and relation must hold (an AND).
public struct PatternAlternative: Hashable, Sendable {
    public var cells: [CellConstraint]
    public var relations: [CellRelation]
    /// Sorted.
    public var requires: [Requirement]

    public init(_ cells: CellConstraint..., relations: [CellRelation] = [], requires: [Requirement] = []) {
        self.cells = cells
        self.relations = relations
        self.requires = Array(Set(requires)).sorted()
    }
}
