public extension PRReportDocument {
    /// A production hunk named by a link or a where-to-look entry (CL-7).
    struct HunkRef: Hashable, Sendable, Encodable {
        /// `Sources/Ledger/Money.swift:41-58`, or `… (removed)` for a pure deletion.
        public var id: String
        public var path: String
        public var start: Int
        public var end: Int
        public var removed: Bool

        init(_ hunk: HunkID) {
            id = hunk.description
            path = hunk.path
            start = hunk.start
            end = hunk.end
            removed = hunk.removed
        }
    }
}
