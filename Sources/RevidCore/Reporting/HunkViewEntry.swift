/// One production hunk in WL-4's view, with the rows linked to it (E51).
struct HunkViewEntry: Hashable, Sendable {
    var hunk: ProductionHunk
    /// The most severe primary level among the linked rows; `nil` when no row links the hunk.
    var level: VerdictLevel?
    /// The lines shown, in table order (RP-3).
    var rows: [HunkViewRow]
    /// Linked rows that collapse in the table (neutral, no annotation), counted, not listed.
    var collapsed: Int
    /// Linked rows past ``HunkView/rowCap``.
    var hidden: Int
}
