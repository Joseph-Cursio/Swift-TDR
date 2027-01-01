public extension PRReportDocument {
    /// One matrix row (§6.4): identity, class, row facts, the four cells by arm and the verdict.
    struct Row: Hashable, Sendable, Encodable {
        public var id: TestKey
        public var baseId: TestKey?
        public var headId: TestKey?
        public var `class`: ChangeClass
        public var framework: String
        public var file: String
        /// E143: the line of `file` on which the test starts.
        public var line: Int?
        public var changesOutcome: Bool
        public var repeated: Bool
        public var selectionDependent: Bool
        public var facts: RowFacts
        /// ID-6: the match's `method`, `score` and `threshold`; absent for New and Dropped rows.
        public var match: TestMatch?
        /// ID-4: the static case delta's annotation, `1 case added (static)`; absent when the row has
        /// none. No case-level outcome is claimed: the cells are the parameterised test's.
        public var caseDelta: String?
        /// Every arm, keyed `R00`, `R01`, `R10`, `R11`; arms outside the tier read NOT-MEANINGFUL.
        public var cells: [String: Cell]
        /// `nil` when the findings engine did not run.
        public var verdict: Verdict?

        init(_ row: MatrixRow) {
            id = row.key
            baseId = row.baseKey
            headId = row.headKey
            self.class = row.changeClass
            framework = row.framework
            file = row.file
            line = row.line
            changesOutcome = row.changesOutcome
            repeated = row.repeated
            selectionDependent = row.selectionDependent
            facts = row.facts
            match = row.match
            caseDelta = row.caseDelta?.annotation
            cells = Dictionary(row.cells.map { ($0.arm.rawValue, Cell($0)) }) { first, _ in first }
            verdict = row.verdict.map(Verdict.init)
        }
    }
}
