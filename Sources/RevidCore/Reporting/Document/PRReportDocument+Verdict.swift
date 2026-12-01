public extension PRReportDocument {
    /// The findings engine's verdict on a row (FI-1, FI-10, NZ-1, WL-1).
    struct Verdict: Hashable, Sendable, Encodable {
        public var primary: RuleID
        public var level: VerdictLevel
        public var countsInK: Bool
        /// NZ-1: the row's group ID.
        public var group: String?
        public var annotations: [String]
        public var links: [HunkLinkEntry]
        /// In FI-1 order, the primary's first unless E37's ceiling made the gate primary.
        public var findings: [FindingEntry]

        init(_ verdict: RowVerdict) {
            primary = verdict.primary
            level = verdict.level
            countsInK = verdict.countsInK
            group = verdict.group
            annotations = verdict.annotations
            links = verdict.links.map(HunkLinkEntry.init)
            findings = verdict.findings.map(FindingEntry.init)
        }
    }
}
