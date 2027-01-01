public extension PRReportDocument {
    /// One finding on a row (FI-6): rule, level, title, why flagged, why benign, evidence cells,
    /// links and where to look.
    struct FindingEntry: Hashable, Sendable, Encodable {
        public var rule: RuleID
        public var level: VerdictLevel
        public var title: String
        public var whyFlagged: String
        public var whyBenign: String
        public var evidence: [EvidenceCell]
        public var links: FindingLinks
        public var whereToLook: [WhereToLookEntry]
        /// Gate, H1 and B1: why the row cannot be compared.
        public var reason: String?
        /// Gate: the rules it stopped.
        public var stopped: [StoppedRule]
        public var escalation: String?
        public var annotations: [String]

        init(_ finding: Finding) {
            rule = finding.rule
            level = finding.level
            title = finding.title
            whyFlagged = finding.whyFlagged
            whyBenign = finding.whyBenign
            evidence = finding.evidence
            links = finding.links
            whereToLook = finding.whereToLook.map(WhereToLookEntry.init)
            reason = finding.reason
            stopped = finding.stopped
            escalation = finding.escalation
            annotations = finding.annotations + finding.remarks.map(\.text)
        }
    }
}
