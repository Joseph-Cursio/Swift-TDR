/// A rule's cell pattern: alternatives joined by OR (E34).
public struct RowPattern: Hashable, Sendable {
    public var alternatives: [PatternAlternative]

    public init(_ alternatives: PatternAlternative...) {
        self.alternatives = alternatives
    }

    public init(alternatives: [PatternAlternative]) {
        self.alternatives = alternatives
    }

    /// A pattern of one alternative.
    public static func cells(_ cells: CellConstraint..., relations: [CellRelation] = []) -> Self {
        var alternative = PatternAlternative()
        alternative.cells = cells
        alternative.relations = relations
        return Self(alternative)
    }

    /// No cells: the rule is decided outside the row pattern (run-level, B1, Z1, hunk rules).
    public static let noCells = Self(alternatives: [])
}
