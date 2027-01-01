import TDReviewCore
import Testing

/// ID-3, E18, E119: results of tests whose declarations still share a key after the file tie-breaker.
@Suite("Declarations that share a key: whose result a run's result is (ID-3, E119)")
struct SharedKeyReadingTests {
    private static let file = "Tests/M/S.swift"
    private static let other = "Tests/M/T.swift"

    private static func key(_ file: String? = Self.file) -> TestKey {
        TestKey(module: "M", suitePath: ["S"], name: "t()", tieBreakerFile: file)
    }

    private static func result(
        _ outcome: Outcome, file: String? = Self.file, line: Int? = nil, id: String = "M.S/t()"
    ) -> TestRunResult {
        TestRunResult(key: key(nil), runnerID: id, file: file, cell: CellResult(outcome: outcome), line: line)
    }

    private static func test(_ lines: ClosedRange<Int>?, namesakes: Int = 2, twins: Int = 2) -> TestDeclaration {
        let span = lines.map { LineSpan(start: $0.lowerBound, end: $0.upperBound) }
        return TestDeclaration(key: key(), span: span, namesakes: namesakes, twins: twins)
    }

    private static func outcome(_ test: TestDeclaration, _ tests: [TestRunResult]) -> Outcome? {
        MatrixBuilder.reading(for: test, in: tests)?.outcome
    }

    @Test("The result on a declaration's lines is its own; a declaration with none on its lines did not run")
    func byLine() {
        let one = [Self.result(.pass, line: 4)]
        #expect(Self.outcome(Self.test(3...5), one) == .pass)
        #expect(Self.outcome(Self.test(7...9), one) == nil)
        let overloads = [Self.result(.pass, line: 3, id: "a"), Self.result(.error, line: 9, id: "b")]
        #expect(Self.outcome(Self.test(3...5), overloads) == .pass)
        #expect(Self.outcome(Self.test(7...9), overloads) == .error)
    }

    @Test("A single declaration in its file keeps its result whatever line the runner gives")
    func singleDeclaration() {
        let moved = [Self.result(.pass, line: 900)]
        #expect(Self.outcome(Self.test(3...5, namesakes: 2, twins: 1), moved) == .pass)
    }

    @Test(
        "One result with no file for two declarations: neither row gets its outcome, and the cell says why",
        arguments: [Outcome.pass, .fail(site: .assertion), .crash, .skipped]
    )
    func unknownDeclaration(_ ran: Outcome) throws {
        let reading = try #require(MatrixBuilder.reading(for: Self.test(3...5), in: [Self.result(ran, file: nil)]))
        let detail = "2 declarations share this test's name and the run reported 1 of them, \(ran.label): "
            + "which one ran is unknown (ID-3)"
        #expect(reading.outcome == .infra(raw: detail))
        #expect(DenyList.violations(in: detail).isEmpty)
    }

    @Test("As many results without a file as declarations: equal outcomes are each one's, others are INFRA")
    func allReported() {
        let both = [Self.result(.pass, file: nil, id: "a"), Self.result(.pass, file: nil, id: "b")]
        #expect(Self.outcome(Self.test(3...5), both) == .pass)
        let differ = [Self.result(.pass, file: nil, id: "a"), Self.result(.error, file: nil, id: "b")]
        #expect(Self.outcome(Self.test(3...5), differ)?.group == .nonBehavioural)
    }

    @Test("A declaration with a cell of its own (DNC) keeps it, and leaves the one result to the other")
    func placedNamesake() {
        let tests = [Self.result(.dncUnit, line: 3), Self.result(.pass, file: nil)]
        let excluded = Self.test(3...5, twins: 1)
        let ran = TestDeclaration(key: Self.key(Self.other), span: nil, namesakes: 2, twins: 1)
        #expect(Self.outcome(excluded, tests) == .dncUnit)
        #expect(Self.outcome(ran, tests) == .pass)
    }

    @Test("NOT-RUN and other cells no run gave are not turned into INFRA")
    func notFromARun() {
        #expect(Self.outcome(Self.test(3...5), [Self.result(.notRun, file: nil)]) == .notRun)
    }

    private static func classified(
        _ lines: ClosedRange<Int>, _ changeClass: ChangeClass = .supportAffected
    ) -> ClassifiedRow {
        let span = LineSpan(start: lines.lowerBound, end: lines.upperBound)
        return ClassifiedRow(
            key: key(), baseKey: changeClass == .new ? nil : key(), headKey: key(), changeClass: changeClass,
            framework: "swift-testing", file: file, baseSpan: span, headSpan: span
        )
    }

    @Test("Two rows with one key get their own cells and their own repeats")
    func rows() {
        let passed = [Self.result(.pass, line: 3, id: "a"), Self.result(.pass, line: 8, id: "b")]
        let failed = [Self.result(.pass, line: 3, id: "a"), Self.result(.error, line: 8, id: "b")]
        let builder = MatrixBuilder(tier: .one, arms: [
            ArmResult(arm: .r00, status: .ran, tests: passed), ArmResult(arm: .r01, status: .ran, tests: failed),
            ArmResult(arm: .r11, status: .ran, tests: passed),
        ]).decidingBaseBroken(nil)
        let classification = ClassificationResult(
            rows: [Self.classified(3...5), Self.classified(7...9)], changedPaths: [], disclosures: [], warnings: []
        )
        let rows = builder.rows(for: classification)
        #expect(rows.map { $0.outcome(.r01) } == [.pass, .error])
        #expect(Set(rows.map(\.identity)).count == 2)
        #expect(builder.repeatRequests(rows).map(\.row) == [rows[1].identity])
    }

    @Test("EX-6: an Unchanged row keeps its full run's cell when a row with its key was selected for the hybrid")
    func selectedTwin() {
        let new = Self.result(.pass, line: 8, id: "b")
        let full = [Self.result(.fail(site: .assertion), line: 3, id: "a"), new]
        let selection = SelectionSummary(hybrid: .r01, keys: [Self.key()], isFull: false)
        let builder = MatrixBuilder(tier: .one, arms: [
            ArmResult(arm: .r00, status: .ran, tests: [Self.result(.pass, line: 3, id: "a")]),
            ArmResult(arm: .r01, status: .ran, tests: [new]),
            ArmResult(arm: .r11, status: .ran, tests: full, selection: selection, selectionTests: [new]),
        ]).decidingBaseBroken(nil)
        let rows = builder.rows(for: ClassificationResult(
            rows: [Self.classified(3...5, .unchanged), Self.classified(7...9, .new)],
            changedPaths: [], disclosures: [], warnings: []
        ))
        #expect(rows[0].outcome(.r00) == .pass)
        #expect(rows[0].outcome(.r11) == .fail(site: .assertion))
        #expect(rows[0].changesOutcome)
        #expect(rows[1].cells.first { $0.arm == .r11 }?.run == .selection)
        #expect(rows[1].outcome(.r11) == .pass)
    }
}
