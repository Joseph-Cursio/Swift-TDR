/// One line under a hunk in WL-4's view: a linked row, or the rows of one NZ-1 group linked to
/// the hunk, shown once.
struct HunkViewRow: Hashable, Sendable {
    /// The row shown: the group's first row in table order.
    var lead: MatrixRow
    /// How many linked rows the line stands for.
    var count: Int
    /// `static`, `stack`, `diagnostic`: how the rows link to the hunk, sorted.
    var methods: [String]
}
