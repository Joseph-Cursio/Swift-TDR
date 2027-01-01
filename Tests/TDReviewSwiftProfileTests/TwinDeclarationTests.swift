import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// ID-3, E119: declarations that share a key and a file, in reruns and failure sites.
@Suite("Twin declarations in reruns and failure sites (ID-3, E119)")
struct TwinDeclarationTests {
    private static let file = "Tests/T/A.swift"
    private static let key = TestKey(module: "T", suitePath: ["A"], name: "t()")

    private static func entry(_ lines: ClosedRange<Int>, framework: String = "swift-testing") -> InventoryEntry {
        var tied = key
        tied.tieBreakerFile = file
        return InventoryEntry(
            key: tied, file: file, span: LineSpan(start: lines.lowerBound, end: lines.upperBound),
            framework: framework, bodyHash: "h"
        )
    }

    @Test("A pending declaration takes the result on its lines and no twin's")
    func rerunMatch() {
        let ran = TestRunResult(
            key: Self.key, runnerID: "T.A/t()/A.swift:4:6", file: Self.file, cell: CellResult(outcome: .pass), line: 4
        )
        let (first, second) = (PendingTest(Self.entry(3...5)), PendingTest(Self.entry(7...9)))
        #expect(first.id != second.id)
        for match in [SwiftTestRun.matcher([ran]), { SwiftTestRun.match($0, in: [ran]) }] {
            #expect(match(first)?.outcome == .pass)
            #expect(match(second) == nil)
        }
        #expect(first.result(CellResult(outcome: .pass)).line == 3)
    }

    @Test("XCTest twins are one test to rerun, and its result names no file")
    func xctestTwins() {
        let pending = SwiftArmRunner.unplaced([3...5, 7...9].map { Self.entry($0, framework: "xctest") })
        #expect(pending.map(\.runnerID) == ["T.A/t()"])
        #expect(pending.first?.file == nil)
        #expect(pending.first?.line == nil)
    }

    @Test("A failure on either twin's lines is at its assertion; with no location there is no one declaration")
    func failureSites() {
        let locator = FailureSiteLocator(entries: [Self.entry(3...5), Self.entry(7...9)], setupSpans: [:])
        for line in [4, 8] {
            let location = IssueLocation(path: Self.file, line: line)
            #expect(locator.site(of: location, test: Self.key, file: Self.file) == .assertion)
        }
        #expect(locator.site(of: IssueLocation(path: Self.file, line: 6), test: Self.key, file: Self.file) == .outside)
        #expect(locator.declaration(of: Self.key, file: Self.file) == nil)
        #expect(locator.declaration(of: Self.key, file: nil) == nil)
    }

    private static func run(
        _ tests: [TestRunResult], exit code: Int32, timedOut: Bool = false, listedAll: Bool = true
    ) -> SwiftTestRun {
        let process = ProcessSegment(
            index: 0, modules: ["T"], completed: code == 0, testCount: tests.count, listedAll: listedAll
        )
        let reading = RunReading(
            channel: SwiftTestingStreamReader.channel, channelVersion: "6.4",
            capabilities: SwiftChannelCapabilities.swiftTesting(assertionSite: false),
            tests: tests, processes: [process], warnings: []
        )
        let outcome = ProcessOutcome(termination: .exited(code), timedOut: timedOut, logPath: "")
        return SwiftTestRun(outcome: outcome, reading: reading, console: "", warnings: [])
    }

    private static func result(_ outcome: Outcome?, line: Int = 4) -> TestRunResult {
        let id = "T.A/t()/A.swift:\(line):6"
        guard let outcome else {
            return TestRunResult(
                key: key, runnerID: id, file: file, unresolved: .startedWhenProcessDied, line: line
            )
        }
        return TestRunResult(key: key, runnerID: id, file: file, cell: CellResult(outcome: outcome), line: line)
    }

    @Test("Whatever its namesake did alone, a declaration the binary does not hold is compiled out")
    func compiledOut() {
        let (ran, absent) = (PendingTest(Self.entry(3...5)), PendingTest(Self.entry(7...9)))
        let runs = [
            Self.run([Self.result(.pass)], exit: 0), Self.run([Self.result(.fail(site: .assertion))], exit: 1),
            Self.run([Self.result(nil)], exit: 1), Self.run([Self.result(nil)], exit: 1, timedOut: true),
        ]
        for run in runs {
            #expect(run.isCompiledOut(absent))
            #expect(!run.isCompiledOut(ran))
        }
        // A process that died while listing its tests does not say which ones it holds.
        #expect(!Self.run([Self.result(nil)], exit: 1, listedAll: false).isCompiledOut(absent))
        #expect(!Self.run([], exit: 1).isCompiledOut(absent))
        #expect(AloneRun.compiledOut.cell.outcome == .notRun)
    }

    @Test("A run alone died with its test when the test is unresolved or a failed run never reported it")
    func diedAlone() {
        let test = PendingTest(Self.entry(3...5))
        #expect(Self.run([Self.result(nil)], exit: 1).died(with: test))
        #expect(Self.run([], exit: 1).died(with: test))
        #expect(!Self.run([], exit: 0).died(with: test))
        #expect(!Self.run([Self.result(.fail(site: .assertion))], exit: 1).died(with: test))
    }

    /// A blind start (no results) over a trapping test, its compiled-out twin and an ordinary test: a run that
    /// selects either twin runs the trap.
    @Test("EX-9: a compiled-out twin is not rerun with the pool, so its trapping twin costs no other test")
    func blindRun() {
        var other = Self.entry(20...22)
        other.key = TestKey(module: "T", suitePath: ["A"], name: "x()")
        let tests = [Self.entry(3...5), Self.entry(7...9), other].map { PendingTest($0).asRunning() }
        let plain = TestRunResult(
            key: other.key, runnerID: "T.A/x()/A.swift:20:6", file: Self.file, cell: CellResult(outcome: .pass),
            line: 20
        )
        let start = AttributionState(
            tests, first: TogetherRun(tests: nil, crashed: false, stopped: false), processLimit: 10, splitAbove: 8
        )
        var together: [[String]] = []
        let phase = CrashAttribution.attribute(
            start, split: { [$0] },
            alone: { test in
                guard test.key.name == "t()" else { return .finished(CellResult(outcome: .pass)) }
                let run = Self.run([Self.result(nil)], exit: 1)
                return run.isCompiledOut(test) ? .compiledOut : .crashed(CellResult(outcome: .crash))
            },
            together: { chunk in
                together.append(chunk.map(\.key.name))
                let traps = chunk.contains { $0.key.name == "t()" }
                return TogetherRun(
                    tests: traps ? [Self.result(nil)] : [plain], crashed: traps, stopped: false, listed: ["T"]
                )
            }
        )
        #expect(together == [["x()"]])
        #expect(phase.tests.map { "\($0.line ?? 0) \($0.outcome?.label ?? "-")" }.sorted()
            == ["20 PASS", "3 CRASH", "7 NOT-RUN"])
        #expect(phase.unreproducedCrash == nil)
        #expect(phase.warnings.isEmpty)
    }

    @Test("CR1: overloads that crash only together are two suspects, each rerun alone (E119)")
    func overloadsCrashTogether() throws {
        let tests = [Self.entry(3...5), Self.entry(7...9)].map { PendingTest($0).asRunning() }
        let start = AttributionState(
            tests, first: TogetherRun(tests: [], crashed: true, stopped: false), processLimit: 10, splitAbove: 8
        )
        let phase = CrashAttribution.attribute(
            start, split: { [$0] }, alone: { _ in .finished(CellResult(outcome: .pass)) },
            together: { _ in TogetherRun(tests: nil, crashed: true, stopped: false) }
        )
        let record = try #require(phase.unreproducedCrash)
        #expect(record.suspects.map(\.line) == [3, 7])
        #expect(record.rerunAlone == record.suspects)
    }

    @Test("EX-9: a pool run that lists only the namesake settles the compiled-out twin")
    func poolRun() {
        let absent = PendingTest(Self.entry(7...9))
        let start = AttributionState(
            [absent], first: TogetherRun(tests: [], crashed: false, stopped: true), processLimit: 10, splitAbove: 8
        )
        let phase = CrashAttribution.attribute(
            start, split: { [$0] }, alone: { _ in .finished(nil) },
            together: { _ in
                TogetherRun(tests: [Self.result(.pass)], crashed: false, stopped: false, listed: ["T"])
            }
        )
        #expect(phase.tests.map(\.outcome) == [.notRun])
        #expect(phase.warnings.isEmpty)
    }

    @Test("A result from another file is a namesake's when there is one; otherwise it is the test's")
    func otherFile() {
        let elsewhere = TestRunResult(
            key: Self.key, runnerID: "T.A/t()/B.swift:4:6", file: "Tests/T/B.swift", cell: CellResult(outcome: .pass),
            line: 4
        )
        var single = Self.entry(3...5)
        let tied = PendingTest(single)
        single.key.tieBreakerFile = nil
        #expect(SwiftTestRun.match(tied, in: [elsewhere]) == nil)
        #expect(SwiftTestRun.matcher([elsewhere])(tied) == nil)
        #expect(SwiftTestRun.match(PendingTest(single), in: [elsewhere])?.outcome == .pass)
    }

    @Test("EX-5: a repeat selected by key takes the result on its own lines")
    func repeatTarget() throws {
        var tied = Self.key
        tied.tieBreakerFile = Self.file
        let test = TestDeclaration(key: tied, span: LineSpan(start: 7, end: 9), namesakes: 2, twins: 2)
        let row = MatrixRow(
            key: tied, baseKey: tied, headKey: tied, changeClass: .unchanged, framework: "swift-testing",
            file: Self.file, cells: [], baseTest: test, headTest: test
        )
        let rerun = PendingTest(Self.entry(7...9)).result(CellResult(outcome: .error))
        let targets = SwiftMatrixPipeline.repeatTargets(
            [RepeatRequest(row: row.identity, arms: [.r11])], rows: [row], arm: .r11,
            result: ArmResult(arm: .r11, status: .ran, tests: [rerun])
        )
        let target = try #require(targets.first)
        let outcomes: [(line: Int, outcome: Outcome)] = [(4, .pass), (8, .error)]
        let results = outcomes.map { line, outcome in
            TestRunResult(
                key: Self.key, runnerID: "T.A/t()/A.swift:\(line):6", file: Self.file,
                cell: CellResult(outcome: outcome), line: line
            )
        }
        #expect(SwiftTestRun.match(target.test, in: results)?.outcome == .error)
    }

    @Test("EX-5: an XCTest repeat keeps its outcome when a namesake's cell came from repair, not from the repeat")
    func repeatOfNamesake() {
        // E18's reading of the repeat alone would see one result for two declarations: INFRA, and no FLAKY.
        let test = PendingTest(Self.entry(3...5, framework: "xctest")).unplaced()
        let other = PendingTest(Self.entry(7...9))
        let targets = [test, other].enumerated().map { index, pending in
            let span = LineSpan(start: index + 1, end: index + 1)
            return SwiftMatrixPipeline.RepeatTarget(row: RowIdentity(key: Self.key, headSpan: span), test: pending)
        }
        let runs = [Outcome.pass, .error].map { outcome in
            [test.result(CellResult(outcome: outcome)), other.result(CellResult(outcome: .pass))]
        }
        let cells = SwiftMatrixPipeline.repeatedCells(targets, runs: runs)
        #expect(cells[targets[0].row]?.map(\.outcome) == [.pass, .error])
        #expect(cells[targets[1].row]?.map(\.outcome) == [.pass, .pass])
    }
}
