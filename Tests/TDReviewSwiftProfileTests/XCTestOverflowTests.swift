import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E121 (#48): the XCTest tests a stopped run left past the rerun limit.
@Suite("EX-9 (E121): XCTest tests past the rerun limit are rerun together, then alone in overtime")
struct XCTestOverflowTests {
    private static let tests = (0..<250).map { index in
        let key = TestKey(module: "T", suitePath: ["K"], name: "test\(1_000 + index)")
        return PendingTest(TestRunResult(
            key: key, runnerID: key.description, file: nil, unresolved: .startedWhenProcessDied
        ))
    }

    /// `swift test --parallel` with `workers` processes over `tests` in order: a hang keeps its worker, and once all
    /// of them hang the tests not yet started are killed as they start.
    private static func together(_ tests: [PendingTest], hangs: Set<String>, workers: Int) -> SwiftTestRun {
        var hung = 0
        let results = tests.map { test in
            let killed = hung >= workers
            if hangs.contains(test.runnerID) { hung += 1 }
            let cell = killed || hangs.contains(test.runnerID)
                ? CellResult(outcome: .crash, issues: [
                    IssueEvidence(location: nil, message: XCTestResultReader.endedWithoutResult),
                ])
                : CellResult(outcome: .pass)
            return test.result(cell)
        }
        return SwiftTestRun(
            outcome: ProcessOutcome(termination: .exited(1), timedOut: hung > 0, logPath: ""),
            reading: RunReading(
                channel: XCTestResultReader.channel, channelVersion: nil,
                capabilities: SwiftChannelCapabilities.swiftTesting(assertionSite: false),
                tests: results, processes: [], warnings: []
            ),
            console: "", warnings: []
        )
    }

    private struct Trace {
        var together = 0
        var alone: [String] = []
    }

    private static func rerun(
        hangs: Set<String>,
        workers: Int = 4,
        overtime: RerunOvertime = ArmSettings(scratchRoot: "/tmp").overtime,
        blind: Bool = false
    ) -> (overflow: XCTestOverflow, trace: Trace) {
        var overflow = XCTestOverflow(tests, overtime: overtime)
        var trace = Trace()
        overflow.rerun(
            width: workers, split: { [$0] },
            together: { chunk in
                trace.together += 1
                var run = together(chunk, hangs: hangs, workers: workers)
                if blind { run.reading = nil }
                return run
            },
            alone: { test in
                trace.alone.append(test.runnerID)
                return hangs.contains(test.runnerID)
                    ? .timedOut(CellResult(outcome: .timeout)) : .finished(CellResult(outcome: .pass))
            }
        )
        return (overflow, trace)
    }

    private static func count(_ overflow: XCTestOverflow, _ outcome: Outcome) -> Int {
        overflow.phase.tests.filter { $0.outcome == outcome }.count
    }

    @Test("No hang left: one process gives every outcome")
    func none() {
        let (overflow, trace) = Self.rerun(hangs: [])
        #expect(trace.together == 1 && trace.alone.isEmpty)
        #expect(Self.count(overflow, .pass) == 250 && overflow.pending.isEmpty)
        #expect(overflow.phase.overtime == RerunOvertime(processes: 1, stops: 0) && overflow.phase.reruns == 0)
    }

    @Test("Fewer hangs than workers: only they run alone, and read TIMEOUT")
    func fewHangs() {
        let hangs = Set([3, 100, 249].map { Self.tests[$0].runnerID })
        let (overflow, trace) = Self.rerun(hangs: hangs)
        #expect(Set(trace.alone) == hangs)
        #expect(Self.count(overflow, .timeout) == 3 && Self.count(overflow, .pass) == 247)
    }

    @Test("More hangs than workers: cut until every test can start, so only the hung ones are left")
    func manyHangs() {
        let hangs = Set((10..<16).map { Self.tests[$0].runnerID })
        let (overflow, trace) = Self.rerun(hangs: hangs)
        // All 250; the 240 left in eighths; the 30 with the hangs in eighths, of which two hold a hang.
        #expect(trace.together == 1 + 8 + 8 && Set(trace.alone) == hangs)
        #expect(Self.count(overflow, .timeout) == 6 && Self.count(overflow, .pass) == 244)
        #expect(overflow.phase.overtime.stops == 10)
        #expect(overflow.pending.isEmpty)
    }

    @Test("The stops end overtime, and what is left stays pending")
    func stopLimit() {
        let hangs = Set((10..<30).map { Self.tests[$0].runnerID })
        let (overflow, _) = Self.rerun(hangs: hangs, overtime: RerunOvertime(processes: 300, stops: 5))
        #expect(overflow.phase.overtime.stops == 5)
        #expect(overflow.phase.tests.count + overflow.pending.count == 250)
        #expect(Set(overflow.pending.map(\.runnerID)).isSuperset(of: hangs))
    }

    @Test("A run that wrote no results leaves every test to run alone, up to the process limit")
    func blind() {
        let (overflow, trace) = Self.rerun(
            hangs: [], overtime: RerunOvertime(processes: 101, stops: 10), blind: true
        )
        #expect(trace.together == 1 && trace.alone.count == 100)
        #expect(Self.count(overflow, .pass) == 100 && overflow.pending.count == 150)
    }

    @Test("A run that ended normally without some tests: they stay pending and never run alone; its warnings are kept")
    func unlisted() {
        var overflow = XCTestOverflow(Self.tests, overtime: ArmSettings(scratchRoot: "/tmp").overtime)
        overflow.rerun(
            width: 4, split: { [$0] },
            together: { chunk in
                var run = Self.together(Array(chunk.prefix(100)), hangs: [], workers: 4)
                run.warnings = ["a note"]
                return run
            },
            alone: { _ in
                Issue.record("a test the run did not list runs alone")
                return .finished(nil)
            }
        )
        #expect(Self.count(overflow, .pass) == 100 && overflow.pending.count == 150)
        #expect(overflow.phase.warnings == ["rerun: a note"])
    }

    @Test("A failure the console does not explain runs alone")
    func unexplained() {
        var overflow = XCTestOverflow(Array(Self.tests.prefix(3)), overtime: ArmSettings(scratchRoot: "/tmp").overtime)
        var alone: [String] = []
        overflow.rerun(
            width: 4, split: { [$0] },
            together: { chunk in
                var run = Self.together(chunk, hangs: [], workers: 4)
                run.unexplained = [chunk[1].runnerID]
                return run
            },
            alone: { test in
                alone.append(test.runnerID)
                return .finished(CellResult(outcome: .fail(site: .assertion)))
            }
        )
        #expect(alone == [Self.tests[1].runnerID] && Self.count(overflow, .pass) == 2)
    }

    @Test("Without overtime nothing runs")
    func zero() {
        let (overflow, trace) = Self.rerun(hangs: [], overtime: .zero)
        #expect(trace.together == 0 && trace.alone.isEmpty && overflow.pending.count == 250)
    }

    @Test("Chunks measure the patterns they are given")
    func chunkPattern() {
        let size = SwiftTestFilter.xctest(Self.tests[0].key).utf8.count
        let chunks = SwiftTestFilter.chunks(Array(Self.tests.prefix(5)), limit: 2 * size + 1) {
            SwiftTestFilter.xctest($0.key)
        }
        #expect(chunks.map(\.count) == [2, 2, 1])
    }
}
