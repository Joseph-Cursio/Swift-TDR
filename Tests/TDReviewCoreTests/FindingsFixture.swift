@testable import TDReviewCore
import Testing

/// Builds matrix rows and findings contexts for the rule-engine tests.
enum FindingsFixture {
    static let swiftTesting = FrameworkCapabilities(framework: "swift-testing", flags: flags(lossy: false))
    static let xctest = FrameworkCapabilities(framework: "xctest", flags: flags(lossy: true))

    static func flags(lossy: Bool, assertionSite: Bool = true) -> CapabilityFlags {
        CapabilityFlags(
            reportsSkipped: !lossy, reportsExpectedFailure: !lossy, reportsXPass: !lossy, caseIdentity: false,
            excludeGranularity: .file, assertionSite: assertionSite, stackFrames: false,
            inProcessParallelism: !lossy, isolatedRun: true
        )
    }

    static func key(_ name: String, module: String = "LibTests") -> TestKey {
        TestKey(module: module, suitePath: ["S"], name: name)
    }

    /// A row of `changeClass` with `cells`; arms not given read `·`.
    static func row(
        _ changeClass: ChangeClass,
        _ cells: [Arm: Outcome],
        name: String = "t()",
        framework: String = "swift-testing",
        facts: RowFacts = RowFacts()
    ) -> MatrixRow {
        let key = key(name)
        var row = MatrixRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: [.dropped, .silenced].contains(changeClass) ? nil : key,
            changeClass: changeClass,
            framework: framework,
            file: "Tests/LibTests/S.swift",
            cells: Arm.allCases.map { ArmCell(arm: $0, cell: CellResult(outcome: cells[$0] ?? .notMeaningful)) },
            facts: facts
        )
        row.changesOutcome = MatrixBuilder.changesOutcome(row, tier: .two)
        return row
    }

    static func context(
        tier: Tier = .two,
        baseBroken: String? = nil,
        linkage: LinkageReport = .notBuilt("not run"),
        capabilities: [FrameworkCapabilities] = [swiftTesting, xctest]
    ) -> FindingsContext {
        var context = FindingsContext(tier: tier, arms: [], capabilities: capabilities, baseBroken: baseBroken)
        context.linkage = linkage
        return context
    }

    /// A head without the rows' test target (E155).
    static var withoutTestTargets: FindingsContext {
        var context = context()
        context.headTestModules = []
        return context
    }

    static func evaluate(_ rows: [MatrixRow], context: FindingsContext = context()) throws -> FindingsOutcome {
        let tiered = rows.map { row in
            var copy = row
            copy.changesOutcome = MatrixBuilder.changesOutcome(row, tier: context.tier)
            return copy
        }
        return FindingsEngine(table: try RuleTable.standard(), context: context).evaluate(tiered)
    }

    static func verdict(_ row: MatrixRow, context: FindingsContext = context()) throws -> RowVerdict {
        let outcome = try evaluate([row], context: context)
        return try #require(outcome.rows.first?.verdict)
    }

    /// `row` with known issues at `old` lines of its test file in R01 and `new` ones in R11.
    static func withKnownIssues(
        _ row: MatrixRow, old: [Int], new: [Int], notRecorded: Bool = false
    ) -> MatrixRow {
        var copy = row
        for index in copy.cells.indices where [.r01, .r11].contains(copy.cells[index].arm) {
            let lines = copy.cells[index].arm == .r11 ? new : old
            let locations = lines.map { IssueLocation(path: "Tests/LibTests/S.swift", line: $0, column: 5) }
            copy.cells[index].cell.knownIssues = KnownIssueRecord(
                happened: locations, notRecorded: notRecorded && copy.cells[index].arm == .r01
            )
        }
        return copy
    }

    /// `row` with `arm`'s cell carrying one issue with `message` (its outcome kept).
    static func withIssue(_ row: MatrixRow, _ arm: Arm, _ message: String) -> MatrixRow {
        var copy = row
        guard let index = copy.cells.firstIndex(where: { $0.arm == arm }) else {
            return copy
        }
        let issue = IssueEvidence(location: IssueLocation(path: "Tests/LibTests/S.swift", line: 3), message: message)
        copy.cells[index].cell = CellResult(outcome: copy.cells[index].cell.outcome, issues: [issue])
        return copy
    }

    static func hunk(_ path: String, _ start: Int, _ end: Int) -> HunkID {
        HunkID(path: path, start: start, end: end)
    }

    static func link(_ hunk: HunkID) -> HunkLink {
        HunkLink(hunk: hunk, via: .static, sides: [.head], symbols: ["f"])
    }

    /// Built linkage with `links` per row name.
    static func linkage(_ links: [String: [HunkID]], diagnostics: [String: [HunkID]] = [:]) -> LinkageReport {
        let hunks = Set(links.values.flatMap(\.self) + diagnostics.values.flatMap(\.self)).map { id in
            ProductionHunk(
                id: id, path: id.path, module: "Lib", change: .modified,
                spans: HunkSpans(
                    preImage: LineSpan(start: id.start, end: id.end), postImage: LineSpan(start: id.start, end: id.end)
                )
            )
        }
        return LinkageReport(
            state: .built, hunks: hunks,
            rows: links.map { RowHunkLinks(key: key($0.key), links: $0.value.map(link)) },
            diagnostics: diagnostics.map { RowDiagnosticHunks(key: key($0.key), hunks: $0.value) },
            moduleReach: ModuleReach(reach: ["LibTests": ["Lib"]])
        )
    }
}
