public extension PRReportDocument {
    /// One cell (§6.5): its outcome, the label the table prints, and its NO-2 evidence.
    struct Cell: Hashable, Sendable, Encodable {
        public var outcome: Outcome
        /// `FAIL@A`, `DNC(unit)`, `FLAKY(2/3)`: the outcome's §6.5 label.
        public var label: String
        /// EX-6: `full`, or `selection` for a pure arm's cell for a row its hybrid partner ran; that cell
        /// is the swap-back INFRA when the arm's own tree did not rebuild, and its arm entry then has no
        /// `selection` (E92).
        public var run: CellRun
        public var provenance: Provenance
        public var issues: [IssueEvidence]
        public var log: String?
        /// EX-6: the pure partner's full-run cell when it differs from its selection rerun.
        public var fullRun: FullRunCell?
        /// WL-6: outcome cells never come from a coverage run; no instrumented build feeds a cell.
        public let instrumented = false

        init(_ armCell: ArmCell) {
            outcome = armCell.cell.outcome
            label = armCell.cell.outcome.label
            run = armCell.run
            provenance = armCell.cell.provenance
            issues = armCell.cell.issues
            log = armCell.cell.log
            fullRun = armCell.fullRunCell.map(FullRunCell.init)
        }
    }

    /// A cell's full-run result (EX-6).
    struct FullRunCell: Hashable, Sendable, Encodable {
        public var outcome: Outcome
        public var label: String
        public var provenance: Provenance
        public var issues: [IssueEvidence]
        public var log: String?
        /// WL-6: outcome cells never come from a coverage run; no instrumented build feeds a cell.
        public let instrumented = false

        init(_ cell: CellResult) {
            outcome = cell.outcome
            label = cell.outcome.label
            provenance = cell.provenance
            issues = cell.issues
            log = cell.log
        }
    }
}
