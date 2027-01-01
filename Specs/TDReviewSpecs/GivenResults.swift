import Gherkin
import TDReviewCore
import TDReviewSwiftProfile

/// What each test of a pull request gave in each arm, as the scenario says it: `td-review pr` would have to build and
/// run the package four times to find out.
struct GivenResults {
    /// The columns `Given the tests give:` can have.
    enum CellColumn: String, CaseIterable {
        case test
        case r00 = "R00"
        case r10 = "R10"
        case r01 = "R01"
        case r11 = "R11"
    }

    /// The columns `Given the failures are:` can have.
    enum FailureColumn: String, CaseIterable {
        case test, cell, message, detail, place
    }

    /// The version the reports of the scenarios name.
    static let toolVersion = "0.1.0-dev"
    /// The compiler's error when a scenario says that a revision doesn't build.
    static let buildError = "cannot find 'exchangeRate' in scope"

    /// Each test's results, by the name the report prints; nil when the scenario gives none.
    private var cells: [String: [Arm: Outcome]]?
    private var failures: [String: [Arm: [IssueEvidence]]] = [:]

    /// `Given the tests give:`.
    mutating func setCells(_ dataTable: DataTable) throws {
        try expect(cells == nil, "The scenario gives the tests' results twice.")
        let table = try StepTable<CellColumn>(dataTable, first: .test)
        var given: [String: [Arm: Outcome]] = [:]
        for row in table.rows {
            try expect(given[row[0]] == nil, "The table has \(row[0]) twice.")
            var outcomes: [Arm: Outcome] = [:]
            for (column, text) in zip(table.columns, row).dropFirst() where !text.isEmpty {
                outcomes[try RunWorld.arm(column.rawValue)] = try OutcomeText.outcome(text)
            }
            given[row[0]] = outcomes
        }
        cells = given
    }

    /// `Given the failures are:`: what the runner said of a cell, which has to be one that isn't a pass.
    mutating func setFailures(_ dataTable: DataTable) throws {
        try expect(failures.isEmpty, "The scenario gives the failures twice.")
        let table = try StepTable<FailureColumn>(dataTable, first: .test)
        for row in table.rows {
            let text = Dictionary(uniqueKeysWithValues: zip(table.columns, row))
            let arm = try RunWorld.arm(text[.cell] ?? "")
            guard let outcome = cells?[row[0]]?[arm], outcome != .pass else {
                throw StepFailure("\(arm.rawValue) of \(row[0]) has no failure: give the tests' results first.")
            }
            let detail = text[.detail] ?? ""
            failures[row[0], default: [:]][arm, default: []].append(IssueEvidence(
                location: try Self.place(text[.place] ?? ""), message: text[.message] ?? "",
                details: detail.isEmpty ? [] : [detail], site: Self.site(of: outcome)
            ))
        }
    }

    /// `rows`, each with the results the scenario gives it. The tests must be the pull request's, no more and no less.
    func applied(to rows: [MatrixRow]) throws -> [MatrixRow] {
        let names = rows.map(\.key.description)
        try expect(
            Set(names) == Set(cells?.keys.map(\.self) ?? []),
            "The pull request's tests are \(names.joined(separator: ", ")). Give the results of each, and of no other."
        )
        return rows.map { row in
            var filled = row
            for index in filled.cells.indices {
                let arm = filled.cells[index].arm
                let given = result(of: row, in: arm) ?? filled.cells[index].cell
                filled.cells[index] = ArmCell(arm: arm, cell: given)
            }
            return filled
        }
    }

    /// The result of `row`'s test in `arm`; nil when the scenario gives none.
    func result(of row: MatrixRow, in arm: Arm) -> CellResult? {
        let name = row.key.description
        return cells?[name]?[arm].map { CellResult(outcome: $0, issues: failures[name]?[arm] ?? []) }
    }

    /// The failures as ``StandInSwift`` reads them: a line for each, its parts apart by tabs.
    func runnerLines() throws -> [String] {
        try (cells ?? [:]).sorted { $0.key < $1.key }.flatMap { test, outcomes in
            try outcomes.sorted { $0.key < $1.key }.map { arm, outcome in
                try expect(
                    [.pass, .fail(site: .assertion)].contains(outcome),
                    "The command's tests can give PASS and FAIL@A only: judge the pull request for \(outcome.label)."
                )
                guard outcome != .pass else { return ["cell", arm.rawValue, test, "PASS"].joined(separator: "\t") }
                let given = failures[test]?[arm] ?? []
                try expect(
                    given.count < 2 && given.first?.location == nil,
                    "The command's tests fail once, at their first #expect: leave the place out."
                )
                return ["cell", arm.rawValue, test, "FAIL@A", given.first?.message ?? "Expectation failed"]
                    .joined(separator: "\t") + "\t" + (given.first?.details.first ?? "")
            }
        }
    }

    /// Whether the scenario gives no result: the class doesn't read the cell, or the test isn't in that commit.
    private static func isEmpty(_ cell: CellResult) -> Bool {
        [.notMeaningful, .absent].contains(cell.outcome)
    }

    /// Fails unless each row has exactly the cells its class is judged by.
    static func checkCells(_ rows: [MatrixRow], tier: Tier, baseBroken: Bool) throws {
        for row in rows {
            let given = row.cells.filter { !isEmpty($0.cell) }.map { ($0.arm, $0.cell.outcome) }
            do {
                try RowWorld.checkCells(
                    Dictionary(uniqueKeysWithValues: given), of: row.changeClass, at: tier, baseBroken: baseBroken
                )
            } catch let failure as StepFailure {
                throw StepFailure("\(row.key.description): \(failure.message)")
            }
        }
    }

    /// The tier's arms with what they read. One whose code doesn't build has the compiler's error, and one that gave
    /// no test a result for a reason of the machine's is INFRA.
    func arms(
        of rows: [MatrixRow], tier: Tier, buildFailed: Set<Revision>, analysis: SwiftRevisionAnalysis
    ) throws -> [ArmResult] {
        let fingerprint = EnvironmentFingerprint(["toolchain": StandInSwift.version])
        return try tier.arms.map { arm in
            let read = rows.compactMap { row in
                row.cell(arm).flatMap { Self.isEmpty($0) ? nil : (row: row, cell: $0) }
            }
            var result = ArmResult(arm: arm, status: .ran, fingerprint: fingerprint)
            result.tests = read.map { row, cell in
                TestRunResult(key: row.key, runnerID: row.key.description, file: row.file, cell: cell)
            }
            if buildFailed.contains(arm.production) {
                try expect(
                    read.allSatisfy { $0.cell.outcome == .dncTarget },
                    "\(arm.rawValue) needs the build that failed, so each of its cells is DNC(target)."
                )
                let file = Self.brokenFile(analysis.result.changedPaths)
                result.status = .buildFailed
                result.statusDetail = "\(file) does not build"
                result.buildDiagnostics = [Self.buildIssue(in: file)]
            } else if !read.isEmpty, read.allSatisfy({ $0.cell.outcome.label == Outcome.infra(raw: nil).label }) {
                result.status = .infra
            }
            result.key = ArmKey(
                arm: arm, base: analysis.base.partitions, head: analysis.head.partitions, fingerprint: fingerprint,
                tool: Self.toolVersion
            )
            return result
        }
    }

    /// `row` with the compiler's error for each cell whose code doesn't build, as `td-review pr` gives it.
    static func addBuildError(in file: String, to row: MatrixRow, of buildFailed: Set<Revision>) -> MatrixRow {
        var told = row
        for index in told.cells.indices where buildFailed.contains(told.cells[index].arm.production) {
            if told.cells[index].cell.outcome == .dncTarget, told.cells[index].cell.issues.isEmpty {
                told.cells[index].cell.issues = [buildIssue(in: file)]
            }
        }
        return told
    }

    private static func buildIssue(in file: String) -> IssueEvidence {
        IssueEvidence(location: IssueLocation(path: file, line: 1, column: 1), message: buildError)
    }

    /// The file the compiler's error is in: the first production file the pull request changes.
    static func brokenFile(_ changed: [ChangedPath]) -> String {
        changed.first { $0.pathClass == .production }?.path ?? "Sources/Ledger/Ledger.swift"
    }

    /// `Tests/LedgerTests/LedgerTests.swift:7:9`, or without the column as XCTest gives it; nil for no text.
    private static func place(_ text: String) throws -> IssueLocation? {
        guard !text.isEmpty else { return nil }
        let parts = text.split(separator: ":").map(String.init)
        guard (2...3).contains(parts.count), let line = Int(parts[1]) else {
            throw StepFailure("\"\(text)\" is no place. Write <file>:<line>:<column>.")
        }
        return IssueLocation(path: parts[0], line: line, column: parts.count == 3 ? Int(parts[2]) : nil)
    }

    private static func site(of outcome: Outcome) -> FailureSite? {
        if case .fail(let site) = outcome { site } else { nil }
    }
}
