/// One hunk of a line diff (CL-7, E44): runs of changes joined when six or fewer unchanged lines
/// separate them (``LineDiff/hunks(_:mergeGap:)``).
public struct LineHunk: Hashable, Sendable {
    /// Exact runs of deleted old lines, in order.
    public var deletedLines: [LineSpan]
    /// Exact runs of inserted new lines, in order.
    public var addedLines: [LineSpan]
    /// For each run of changes in the hunk that deletes nothing: how many old lines come before
    /// it, so the insertion sits between old lines `p` and `p + 1`. In order.
    public var oldInsertionPoints: [Int]
    /// For each run of changes in the hunk that inserts nothing: how many new lines come before
    /// it. In order.
    public var newInsertionPoints: [Int]
    /// E87: the hunk's runs of changes, placed on both sides, in order (empty when the hunk was
    /// built without them).
    public var runs: [LineRun]

    /// A hunk from its parts.
    public init(
        deletedLines: [LineSpan],
        addedLines: [LineSpan],
        oldInsertionPoints: [Int] = [],
        newInsertionPoints: [Int] = [],
        runs: [LineRun] = []
    ) {
        self.deletedLines = deletedLines
        self.addedLines = addedLines
        self.oldInsertionPoints = oldInsertionPoints
        self.newInsertionPoints = newInsertionPoints
        self.runs = runs
    }

    /// The old lines from the first deleted to the last; `nil` for a pure insertion.
    public var preImage: LineSpan? {
        guard let first = deletedLines.first, let last = deletedLines.last else { return nil }
        return LineSpan(start: first.start, end: last.end)
    }

    /// The new lines from the first inserted to the last; `nil` for a pure deletion.
    public var postImage: LineSpan? {
        guard let first = addedLines.first, let last = addedLines.last else { return nil }
        return LineSpan(start: first.start, end: last.end)
    }

    /// The hunk's lines on each side, for ``ProductionHunk``.
    public var spans: HunkSpans {
        HunkSpans(preImage: preImage, postImage: postImage, deletedLines: deletedLines, addedLines: addedLines)
    }

    /// CL-7, E44: the hunk's ID in `path`, over its changed lines in the post-image, or in the
    /// pre-image for a pure deletion.
    public func id(path: String) -> HunkID {
        let span = postImage ?? preImage ?? LineSpan(start: 1, end: 1)
        return HunkID(path: path, start: span.start, end: span.end, removed: postImage == nil)
    }

    /// Joins a later run of changes onto this hunk (E44).
    mutating func append(_ later: Self) {
        deletedLines += later.deletedLines
        addedLines += later.addedLines
        oldInsertionPoints += later.oldInsertionPoints
        newInsertionPoints += later.newInsertionPoints
        runs += later.runs
    }
}
