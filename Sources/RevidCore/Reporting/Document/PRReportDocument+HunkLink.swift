public extension PRReportDocument {
    /// A row's link to a production hunk (WL-1).
    struct HunkLinkEntry: Hashable, Sendable, Encodable {
        public var hunk: HunkRef
        public var link: LinkMethod
        /// The sides whose test version made the link: `base`, `head`.
        public var sides: [Revision]
        /// The changed symbols' names that matched.
        public var symbols: [String]

        init(_ link: HunkLink) {
            hunk = HunkRef(link.hunk)
            self.link = link.via
            sides = link.sides
            symbols = link.symbols
        }
    }
}
