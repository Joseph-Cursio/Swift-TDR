/// One run of changes of a line diff (CL-7, E44, E87): deletions and insertions with no unchanged
/// line between them, placed on both sides, so the unchanged lines between two runs can be paired.
public struct LineRun: Hashable, Sendable {
    /// How many old lines come before the run.
    public var oldBefore: Int
    /// How many new lines come before the run.
    public var newBefore: Int
    /// How many old lines the run deletes.
    public var deletedCount: Int
    /// How many new lines the run inserts.
    public var addedCount: Int

    /// A run from its parts.
    public init(oldBefore: Int, newBefore: Int, deletedCount: Int, addedCount: Int) {
        self.oldBefore = oldBefore
        self.newBefore = newBefore
        self.deletedCount = deletedCount
        self.addedCount = addedCount
    }

    /// The old lines the run deletes; `nil` when it deletes none.
    public var deleted: LineSpan? {
        deletedCount == 0 ? nil : LineSpan(start: oldBefore + 1, end: oldBefore + deletedCount)
    }

    /// The new lines the run inserts; `nil` when it inserts none.
    public var added: LineSpan? {
        addedCount == 0 ? nil : LineSpan(start: newBefore + 1, end: newBefore + addedCount)
    }

    /// The last old line before the next run: the run's last deleted line, or `oldBefore`.
    public var oldEnd: Int { oldBefore + deletedCount }

    /// The last new line before the next run: the run's last inserted line, or `newBefore`.
    public var newEnd: Int { newBefore + addedCount }
}
