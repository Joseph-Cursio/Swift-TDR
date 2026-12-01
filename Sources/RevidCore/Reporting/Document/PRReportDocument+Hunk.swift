public extension PRReportDocument {
    /// One production hunk (CL-7) with its changed symbols and its evidence items (WL-4), in the
    /// hunk view's order: the most severe linked level first, unlinked hunks last.
    struct Hunk: Hashable, Sendable, Encodable {
        public var id: String
        public var path: String
        public var start: Int
        public var end: Int
        public var removed: Bool
        public var module: String?
        public var change: ChangedPath.Change
        public var preImage: LineSpan?
        public var postImage: LineSpan?
        public var deletedLines: [LineSpan]
        public var addedLines: [LineSpan]
        public var baseSymbols: [ChangedSymbol]
        public var headSymbols: [ChangedSymbol]
        /// The most severe primary level among the linked rows; absent when no row links it.
        public var level: VerdictLevel?
        /// Every linked row, ungrouped and uncapped, in the table's order.
        public var evidence: [EvidenceItem]

        init(_ entry: HunkViewEntry) {
            let hunk = entry.hunk
            id = hunk.id.description
            path = hunk.path
            start = hunk.id.start
            end = hunk.id.end
            removed = hunk.id.removed
            module = hunk.module
            change = hunk.change
            preImage = hunk.preImage
            postImage = hunk.postImage
            deletedLines = hunk.deletedLines
            addedLines = hunk.addedLines
            baseSymbols = hunk.baseSymbols
            headSymbols = hunk.headSymbols
            level = entry.level
            evidence = entry.rows.compactMap(EvidenceItem.init)
        }
    }
}
