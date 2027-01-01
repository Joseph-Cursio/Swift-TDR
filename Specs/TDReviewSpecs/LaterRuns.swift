import Gherkin
import TDReviewCore

/// What the runs after the first gave, for the cells TD-Review runs again (EX-5). `td-review pr` runs such a cell three
/// times unless it is told otherwise.
struct LaterRuns {
    /// The columns `Given the runs after the first give:` has.
    enum Column: String, CaseIterable {
        case test
        case arm = "cell"
        case second, third
    }

    /// One cell's second and third results.
    struct Cell {
        var test: TestKey
        var arm: Arm
        var results: [CellResult]
    }

    private(set) var cells: [Cell]

    init(cells: [Cell] = []) {
        self.cells = cells
    }

    init(_ dataTable: DataTable) throws {
        self.init()
        let table = try StepTable<Column>(dataTable, first: .test)
        try expect(table.columns.count == Column.allCases.count, "Each cell needs a second and a third result.")
        for row in table.rows {
            let text = Dictionary(uniqueKeysWithValues: zip(table.columns, row))
            let key = try RunWorld.key(text[.test] ?? "")
            let arm = try RunWorld.arm(text[.arm] ?? "")
            try expect(
                !cells.contains { $0.test == key && $0.arm == arm },
                "The table has \(arm.rawValue) of \(key.description) twice."
            )
            let results = try [text[.second], text[.third]].map { try Self.result($0 ?? "") }
            cells.append(Cell(test: key, arm: arm, results: results))
        }
    }

    /// What one more run of a test that is already built can give. Joining the runs would drop any other result
    /// without a word.
    private static func result(_ text: String) throws -> CellResult {
        let outcome = try OutcomeText.outcome(text)
        let withoutResult: [Outcome] = [.notRun, .unattributed, .cancelled, .infra(raw: nil)]
        try expect(
            [.green, .red, .declared].contains(outcome.group) || withoutResult.contains(outcome),
            "One more run of a test that is already built can't give \(outcome.label)."
        )
        return CellResult(outcome: outcome)
    }

    /// `rows` with each cell of `requests` joined with its later runs, as `td-review pr` joins them. A cell this has no
    /// results for gives its first result again. Results for a cell that isn't run again fail: nothing reads them.
    func joined(
        to rows: [MatrixRow], requests: [RepeatRequest], tier: Tier, runs: Int = Column.allCases.count - 1
    ) throws -> [MatrixRow] {
        for cell in cells {
            let row = rows.first { $0.key == cell.test }
            try expect(
                requests.contains { $0.row == row?.identity && $0.arms.contains(cell.arm) },
                "\(cell.arm.rawValue) of \(cell.test.description) isn't run again, so it has no second result."
            )
        }
        return rows.map { row in
            guard let request = requests.first(where: { $0.row == row.identity }) else { return row }
            var updated = row
            updated.repeated = true
            for index in updated.cells.indices where request.arms.contains(updated.cells[index].arm) {
                let arm = updated.cells[index].arm
                let later = cells.first { $0.test == row.key && $0.arm == arm }
                let same = [CellResult](repeating: updated.cells[index].cell, count: runs - 1)
                updated.cells[index] = updated.cells[index].joined(with: later?.results ?? same, asked: runs - 1)
            }
            updated.changesOutcome = MatrixBuilder.changesOutcome(updated, tier: tier)
            return updated
        }
    }
}
