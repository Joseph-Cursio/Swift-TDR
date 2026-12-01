public extension PRReportDocument {
    /// One evidence item on a hunk (WL-4, TK-7). M1 has the behavior instrument only: a linked
    /// row, its primary rule and level, and how it links.
    struct EvidenceItem: Hashable, Sendable, Encodable {
        /// `behavior` in M1; TK-7's other instruments from M2.
        public var instrument: String
        public var row: TestKey
        /// The row's class: a D2 collision's Dropped and New rows share a key.
        public var `class`: ChangeClass
        public var rule: RuleID
        public var level: VerdictLevel
        public var countsInK: Bool
        /// `static`, `stack`, `diagnostic`.
        public var links: [String]
        /// NO-5: `tool-generated` when a cell the primary finding rests on is, else `author`.
        public var provenance: Provenance

        init?(_ row: HunkViewRow) {
            guard let verdict = row.lead.verdict else {
                return nil
            }
            instrument = "behavior"
            self.row = row.lead.key
            self.class = row.lead.changeClass
            rule = verdict.primary
            level = verdict.level
            countsInK = verdict.countsInK
            links = row.methods
            let arms = Set(verdict.primaryFinding.evidence.map(\.arm))
            let generated = row.lead.cells.contains { arms.contains($0.arm) && $0.cell.provenance == .toolGenerated }
            provenance = generated ? .toolGenerated : .author
        }
    }
}
