/// One hunk of a production file's diff, base → head (CL-7, E44), with the symbols its changed
/// lines sit in on each side.
public struct ProductionHunk: Hashable, Sendable, Codable, Comparable {
    public var id: HunkID
    /// Relative to the package root.
    public var path: String
    /// The production target the file belongs to, when the profile knows it.
    public var module: String?
    public var change: ChangedPath.Change
    /// The hunk's lines on each side, `nil` where the side has none (an insertion or a deletion).
    public var preImage: LineSpan?
    public var postImage: LineSpan?
    /// Exact runs of deleted (base) and added (head) lines, in order.
    public var deletedLines: [LineSpan]
    public var addedLines: [LineSpan]
    /// Sorted.
    public var baseSymbols: [ChangedSymbol]
    /// Sorted.
    public var headSymbols: [ChangedSymbol]

    public init(
        id: HunkID,
        path: String,
        module: String?,
        change: ChangedPath.Change,
        spans: HunkSpans,
        symbols: HunkSymbols = HunkSymbols()
    ) {
        self.id = id
        self.path = path
        self.module = module
        self.change = change
        preImage = spans.preImage
        postImage = spans.postImage
        deletedLines = spans.deletedLines
        addedLines = spans.addedLines
        baseSymbols = symbols.base.sorted()
        headSymbols = symbols.head.sorted()
    }

    /// The symbols on `side`.
    public func symbols(_ side: Revision) -> [ChangedSymbol] {
        side == .base ? baseSymbols : headSymbols
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.id < rhs.id
    }
}
