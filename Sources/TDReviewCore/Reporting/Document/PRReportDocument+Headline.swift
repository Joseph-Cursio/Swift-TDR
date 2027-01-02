public extension PRReportDocument {
    /// RP-2 and FI-10: B1, E100's failed head build, k with its breakdown by level, n, the level counts
    /// and held.
    struct Headline: Hashable, Sendable, Encodable {
        /// B1: why the base is broken; absent otherwise.
        public var baseBroken: String?
        /// E100 (1.4): R11's own build failed: its status detail; absent otherwise.
        public var headBroken: String?
        /// E153 (1.13): no test could be compared: the report's first line; absent otherwise.
        public var nothingCompared: String?
        /// FI-10's k after the gate (E41); absent under B1, when the head build failed (E100) or when nothing was
        /// compared (E153).
        public var changed: Int?
        public var total: Int
        public var changedByLevel: [LevelCount]
        /// Test rows by primary level, flagged levels only.
        public var levelCounts: [LevelCount]
        /// Rows whose primary is U1.
        public var held: Int
        public var heldPassedOrSkipped: Int
        public var otherNeutral: Int
        /// TQ-6: new or modified rows in TQ-1's discriminate bucket.
        public var discriminating: Int
        public var s4Excluded: Int
        public var removedTargetRows: Int

        init(_ report: MatrixReport) {
            baseBroken = report.headline.baseBroken
            guard let findings = report.findings else {
                headBroken = report.headline.headBroken?.detail
                nothingCompared = report.headline.nothingCompared?.line
                changed = report.headline.changed
                total = report.headline.total
                changedByLevel = []
                levelCounts = []
                held = report.headline.held
                heldPassedOrSkipped = report.headline.heldPassedOrSkipped
                otherNeutral = 0
                discriminating = 0
                s4Excluded = 0
                removedTargetRows = 0
                return
            }
            headBroken = findings.headBroken?.detail
            nothingCompared = findings.nothingCompared?.line
            changed = findings.changed
            total = findings.total
            changedByLevel = findings.changedByLevel
            levelCounts = findings.levelCounts
            held = findings.held
            heldPassedOrSkipped = findings.heldPassedOrSkipped
            otherNeutral = findings.otherNeutral
            discriminating = findings.discriminating
            s4Excluded = findings.s4Excluded
            removedTargetRows = findings.removedTargetRows
        }
    }
}
