/// The line spans of one hunk on each side (E44).
public struct HunkSpans: Hashable, Sendable {
    public var preImage: LineSpan?
    public var postImage: LineSpan?
    public var deletedLines: [LineSpan]
    public var addedLines: [LineSpan]

    public init(
        preImage: LineSpan?,
        postImage: LineSpan?,
        deletedLines: [LineSpan] = [],
        addedLines: [LineSpan] = []
    ) {
        self.preImage = preImage
        self.postImage = postImage
        self.deletedLines = deletedLines
        self.addedLines = addedLines
    }
}
