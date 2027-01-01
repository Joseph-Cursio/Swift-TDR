public extension PRReportDocument {
    /// RP-1's provenance header: versions, commits, package, tier, arms, repetition, pinned
    /// controls, the rule table, disabled rules, linkage and the disclosure lines.
    struct Header: Hashable, Sendable, Encodable {
        public var tool: NamedVersion
        public var profile: NamedVersion?
        public var base: Commit
        public var head: Commit
        public var packagePath: String
        public var tier: Tier
        public var arms: [ArmEntry]
        public var repetition: Repetition
        public var determinismControls: [DeterminismControl]
        /// Absent when the findings engine did not run.
        public var ruleTable: RuleTableEntry?
        public var disabledRules: [DisabledRule]
        /// Absent when the findings engine did not run.
        public var linkage: LinkageEntry?
        /// CF-3 (E58, schema 1.1): the configuration's file and every key with its source.
        public var config: ConfigReport?
        /// RP-1's disclosure lines: the classification's, the run's, then the findings engine's.
        public var disclosures: [String]
        public var warnings: [String]

        init(_ report: MatrixReport) {
            tool = NamedVersion(name: "td-review", version: report.header.toolVersion)
            profile = report.header.profile.map { NamedVersion(name: $0, version: report.header.profileVersion) }
            base = Commit(sha: report.header.base, selection: report.header.baseSelection)
            head = Commit(sha: report.header.head, selection: report.header.headSelection)
            packagePath = report.header.packagePath
            tier = report.tier
            arms = report.arms.map(ArmEntry.init)
            repetition = Repetition(report.repetition)
            determinismControls = report.controls
            ruleTable = report.findings.map { RuleTableEntry(fingerprint: $0.tableFingerprint, measured: false) }
            disabledRules = report.findings?.disabled ?? []
            linkage = report.linkage.map(LinkageEntry.init)
            config = report.config
            let findingLines = report.findings.map { FindingsProvenance.lines($0, linkage: report.linkage) } ?? []
            disclosures = report.disclosures + [MatrixRenderer.cacheLine, MatrixRenderer.integrityLimit]
                + findingLines
            warnings = report.baseWarnings + report.warnings
        }
    }
}
