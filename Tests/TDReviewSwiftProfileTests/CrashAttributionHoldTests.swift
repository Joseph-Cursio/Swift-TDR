import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E101's held tests, crashed processes with no test running, and the budget a later EX-2 batch names.
@Suite("EX-9 (E101): held tests, a crash with none running, and a batch's budget in the warnings")
struct CrashAttributionHoldTests {
    private typealias Sim = AttributionSimulator

    private static func outcomes(_ phase: ChannelPhase) -> [String: Outcome] {
        Dictionary(uniqueKeysWithValues: phase.tests.compactMap { result in
            result.outcome.map { (result.key.description, $0) }
        })
    }

    private static func count(_ phase: ChannelPhase, _ outcome: Outcome) -> Int {
        phase.tests.filter { $0.outcome == outcome }.count
    }

    @Test("#22: a second trap that had not started at the first crash: both CRASH, every other test passes",
          arguments: [1, 2, 3, 4, 5, 12])
    func secondTrapNotStarted(after offset: Int) {
        var sim = Sim()
        sim.model = .window(width: 8)
        let first = Sim.test("t049a()")
        let second = Sim.test("t" + String(1_049 + offset).dropFirst() + "b()")
        sim.traps = [Sim.name(first), Sim.name(second)]
        let start = sim.outcome(Sim.crowd(200) + [first, second])
        let phase = sim.attribute(start.pending, first: start.run, limit: 100)
        var outcomes = Self.outcomes(phase)
        #expect(outcomes.removeValue(forKey: Sim.name(first)) == .crash)
        #expect(outcomes.removeValue(forKey: Sim.name(second)) == .crash)
        // The first run's window starts at t043; t000 to t042 passed there.
        #expect(phase.tests.count == start.pending.count && start.pending.count == 202 - 43)
        #expect(outcomes.values.allSatisfy { $0 == .pass })
        #expect(phase.warnings.isEmpty)
        #expect(phase.unreproducedCrash == nil)
        // 8 alone, the pool, the second window's fresh suspects alone, the pool again.
        #expect(sim.calls.count == 11 + min(offset, 7))
    }

    @Test("A held test is set aside when the crashed run's fresh suspects all finish alone (a pair split)")
    func heldThenSetAside() throws {
        var sim = Sim()
        sim.model = .window(width: 3)
        let trap = Sim.test("t004a()")
        let crowd = Sim.crowd(10)
        sim.traps = [Sim.name(trap)]
        sim.pairs = [[Sim.name(crowd[4]), Sim.name(crowd[6])]]
        let phase = sim.run(crowd + [trap])
        #expect(Self.outcomes(phase)[Sim.name(trap)] == .crash)
        #expect(Self.outcomes(phase)[Sim.name(crowd[4])] == .unattributed)
        // t000 to t002 passed in the first run.
        #expect(Self.count(phase, .pass) == 6 && phase.tests.count == 8)
        #expect(phase.warnings == [CrashAttribution.leftOverWarning(1)])
        #expect(sim.calls.filter { $0 == .alone(Sim.name(crowd[4])) }.count == 1)
        #expect(sim.calls.count == 7)
        let record = try #require(phase.unreproducedCrash)
        let running = [crowd[4].placed, crowd[5].placed, crowd[6].placed]
        #expect(record == UnreproducedCrash(processes: 1, suspects: running, rerunAlone: running))
    }

    @Test("A half that crashes with none of its tests running: UNATTRIBUTED, W3 for both processes, no record")
    func halfCrashesWithNoneRunning() {
        let crowd = Sim.crowd(20).map { $0.asRunning() }
        let start = AttributionState(
            crowd, first: TogetherRun(tests: [], crashed: true, stopped: false), processLimit: 100, splitAbove: 8
        )
        var calls = 0
        let phase = CrashAttribution.attribute(
            start, split: { [$0] },
            alone: { _ in
                Issue.record("nothing runs alone")
                return .finished(CellResult(outcome: .pass))
            },
            together: { chunk in
                calls += 1
                let dies = chunk.contains { $0.runnerID == crowd[0].runnerID }
                let results = chunk.map { test in
                    dies ? TestRunResult(
                        key: test.key, runnerID: test.runnerID, file: test.file, unresolved: .notStartedWhenProcessDied
                    ) : test.result(CellResult(outcome: .pass))
                }
                return TogetherRun(tests: results, crashed: dies, stopped: false)
            }
        )
        #expect(calls == 2)
        #expect(Self.count(phase, .pass) == 10 && Self.count(phase, .unattributed) == 10)
        #expect(phase.warnings == [
            CrashAttribution.leftOverWarning(10), CrashAttribution.notEvaluatedWarning(2, RerunBudget(limit: 100)),
        ])
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("A crash with none running is not examined when a test it left ran alone, finished, then got no cell")
    func noRunningLeavesTestsThatRanAlone() {
        var sim = Sim()
        sim.model = .window(width: 3)
        let crowd = Sim.crowd(10)
        sim.traps = [Sim.name(crowd[3])]
        sim.hangs = [Sim.name(crowd[4])]
        let crashed = TogetherRun(tests: [], crashed: true, stopped: false)
        let phase = sim.attribute(crowd, first: crashed, limit: 100)
        // The pool run crashes at t003 with t001 and t002 running; they finish alone and run again in
        // the pool run the watchdog stops at t004, so they are set aside.
        let outcomes = Self.outcomes(phase)
        #expect(outcomes[Sim.name(crowd[1])] == .unattributed && outcomes[Sim.name(crowd[2])] == .unattributed)
        #expect(outcomes[Sim.name(crowd[3])] == .crash && outcomes[Sim.name(crowd[4])] == .timeout)
        #expect(Self.count(phase, .pass) == 6)
        #expect(phase.warnings == [
            CrashAttribution.leftOverWarning(2), CrashAttribution.notEvaluatedWarning(1, RerunBudget(limit: 100)),
        ])
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("Running tests that finished alone make a process CR1's though they end UNATTRIBUTED; a later crash is W3")
    func earlierProcessStillRecorded() {
        let crowd = Sim.crowd(6)
        let pending = [crowd[0].asRunning(), crowd[1].asRunning()] + crowd.dropFirst(2)
        let start = AttributionState(
            pending, first: TogetherRun(tests: [], crashed: true, stopped: false), processLimit: 100, splitAbove: 8
        )
        let phase = CrashAttribution.attribute(
            start, split: { [$0] }, alone: { _ in .finished(CellResult(outcome: .pass)) },
            together: { chunk in
                let results = chunk.map { test in
                    TestRunResult(
                        key: test.key, runnerID: test.runnerID, file: test.file, unresolved: .notStartedWhenProcessDied
                    )
                }
                return TogetherRun(tests: results, crashed: true, stopped: false)
            }
        )
        #expect(Self.count(phase, .unattributed) == 6)
        #expect(phase.warnings == [
            CrashAttribution.leftOverWarning(6), CrashAttribution.notEvaluatedWarning(1, RerunBudget(limit: 100)),
        ])
        let both = [crowd[0].placed, crowd[1].placed]
        #expect(phase.unreproducedCrash == UnreproducedCrash(processes: 1, suspects: both, rerunAlone: both))
    }

    @Test("A held test whose crashed run's other suspect was never run alone rides along in the pool run")
    func holdWithSuspectNotRerun() {
        var sim = Sim()
        sim.model = .window(width: 3)
        let crowd = Sim.crowd(10)
        sim.traps = [Sim.name(crowd[2]), Sim.name(crowd[4])]
        let phase = sim.run(crowd, limit: 6)
        // t001 finishes alone, runs again when the pool run crashes at t004 beside t003 and t004; t003
        // finishes alone, t004 gets no process (one is kept for the pool), and t001 rides along.
        let outcomes = Self.outcomes(phase)
        #expect(outcomes[Sim.name(crowd[1])] == .pass)
        #expect(outcomes[Sim.name(crowd[2])] == .crash && outcomes[Sim.name(crowd[4])] == .unattributed)
        #expect(Self.count(phase, .pass) == 8)
        #expect(sim.calls.count == 6)
        #expect(phase.warnings == [
            CrashAttribution.notRerunWarning(1, RerunBudget(limit: 6)),
            CrashAttribution.notEvaluatedWarning(1, RerunBudget(limit: 6)),
        ])
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("A later EX-2 batch with no processes left names the configured limit and what was left")
    func spentBudget() {
        var sim = Sim()
        let trap = Sim.test("traps()", suite: false)
        sim.traps = [Sim.name(trap)]
        sim.model = .sync(width: 5)
        let phase = sim.run(Sim.crowd(9) + [trap], limit: 100, left: 0)
        let spent = RerunBudget(limit: 100, leftAtStart: 0)
        #expect(sim.calls.isEmpty)
        #expect(phase.warnings == [
            CrashAttribution.notRerunWarning(6, spent), CrashAttribution.leftOverWarning(4, spent),
            CrashAttribution.notEvaluatedWarning(1, spent),
        ])
        #expect(phase.warnings.allSatisfy { $0.contains("(limit 100 rerun processes, 0 left for this batch)") })
        #expect(Self.count(phase, .unattributed) == 10)
        #expect(CrashAttribution.leftOverWarning(4, RerunBudget(limit: 100))
            == "4 tests still had no outcome after EX-9's reruns: UNATTRIBUTED")
    }
}
