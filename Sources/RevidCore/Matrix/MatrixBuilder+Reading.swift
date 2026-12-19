/// E18, E119: which of a run's results is a test's.
extension MatrixBuilder {
    /// The run result of the test `key`, declared once in its tree (E119).
    public static func reading(for key: TestKey, in tests: [TestRunResult]) -> TestRunResult? {
        reading(for: TestDeclaration(key: key), in: tests)
    }

    /// The run result of `test`: matched on module, suite path and name, and on the file when the key
    /// carries a tie-breaker (ID-3, SW-5a).
    ///
    /// Declarations that still share the key are told apart by the line given for the test: one with no
    /// result on its lines did not run. A result that names no file (XCTest's) is any namesake's that has
    /// no result of its own. Where the run reported fewer tests than it could be, which of them ran is
    /// unknown, so each one's cell says so.
    public static func reading(for test: TestDeclaration, in tests: [TestRunResult]) -> TestRunResult? {
        let bare = test.key.withoutTieBreaker
        let namesakes = tests.filter { $0.key.withoutTieBreaker == bare }
        guard let file = test.key.tieBreakerFile else {
            return shared(namesakes, declared: 1)
        }
        let inFile = namesakes.filter { $0.file == file }
        if test.twins > 1, let span = test.span, !inFile.isEmpty, inFile.allSatisfy({ $0.line != nil }) {
            let own = inFile.filter { $0.line.map { (span.start...span.end).contains($0) } ?? false }
            return shared(own, declared: 1)
        }
        if !inFile.isEmpty {
            return shared(inFile, declared: test.twins)
        }
        let placed = Set(namesakes.filter { $0.file != nil }.map { Place(file: $0.file, line: $0.line) })
        return shared(namesakes.filter { $0.file == nil }, declared: test.namesakes - placed.count)
    }

    /// The one result of `candidates`, each of which could be any of `declared` tests'.
    private static func shared(_ candidates: [TestRunResult], declared: Int) -> TestRunResult? {
        guard let first = candidates.first else {
            return nil
        }
        if Set(candidates.map { $0.cell?.outcome }).count > 1 {
            // Which result is the row's is unknown, so when they disagree the cell says so instead of
            // picking one.
            return replacing(first, with: CellResult(outcome: .infra(raw: ambiguousKey(candidates.count))))
        }
        let reported = Set(candidates.map(\.runnerID)).count
        if reported < declared, let cell = first.cell, [.green, .red, .declared].contains(cell.outcome.group) {
            let outcome = Outcome.infra(raw: sharedResult(cell.outcome, reported: reported, declared: declared))
            return replacing(first, with: CellResult(outcome: outcome, issues: cell.issues, log: cell.log))
        }
        return first
    }

    private static func replacing(_ result: TestRunResult, with cell: CellResult) -> TestRunResult {
        TestRunResult(key: result.key, runnerID: result.runnerID, file: result.file, cell: cell, line: result.line)
    }

    /// The INFRA detail of a key that names several results that disagree (ID-3).
    static func ambiguousKey(_ count: Int) -> String {
        "\(count) tests share this key after tie-breaking and their outcomes differ (ID-3)"
    }

    /// The INFRA detail of a result that could be any of several declarations' (ID-3, E119).
    static func sharedResult(_ outcome: Outcome, reported: Int, declared: Int) -> String {
        "\(declared) declarations share this test's name and the run reported \(reported) of them, "
            + "\(outcome.label): which one ran is unknown (ID-3)"
    }

    /// Where a result says its test is declared.
    private struct Place: Hashable {
        var file: String?
        var line: Int?
    }
}
