import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E120 (#38): a stopped run with more running tests than the budget runs alone is halved, until two parts hang.
@Suite("EX-9 (E120): a stopped group is halved only when it is larger than the budget")
struct CrashAttributionStopTests {
    private typealias Sim = AttributionSimulator

    private static func count(_ phase: ChannelPhase, _ outcome: Outcome) -> Int {
        phase.tests.filter { $0.outcome == outcome }.count
    }

    @Test("150 running, one hang first, in the middle or last: TIMEOUT, the rest pass, one half stopped",
          arguments: [0, 75, 149])
    func oneHang(position: Int) {
        var sim = Sim()
        let crowd = Sim.crowd(150)
        sim.hangs = [Sim.name(crowd[position])]
        let phase = sim.run(crowd)
        #expect(phase.tests.first { $0.key == crowd[position].key }?.outcome == .timeout)
        #expect(Self.count(phase, .pass) == 149)
        // Two halves, the 75 of the one that hung alone, and the 74 that finished together.
        #expect(sim.calls.count == 78 && sim.aloneCalls == 75)
        #expect(phase.warnings.isEmpty)
    }

    @Test("400 running, the hang last: halved three times, then 50 alone")
    func deep() {
        var sim = Sim()
        let crowd = Sim.crowd(400)
        sim.hangs = [Sim.name(crowd[399])]
        let phase = sim.run(crowd)
        #expect(Self.count(phase, .timeout) == 1 && Self.count(phase, .pass) == 399)
        #expect(sim.calls.count == 57 && sim.aloneCalls == 50)
    }

    @Test("Up to 99 running tests of a stopped run are never halved: each runs alone, then the rest together")
    func withinBudget() {
        var sim = Sim()
        let crowd = Sim.crowd(99)
        sim.hangs = [Sim.name(crowd[98])]
        let phase = sim.run(crowd)
        #expect(Array(sim.calls.prefix(99)) == crowd.map { .alone(Sim.name($0)) })
        #expect(sim.calls.count == 100)
        #expect(Self.count(phase, .timeout) == 1 && Self.count(phase, .pass) == 98)
    }

    @Test("A small budget halving cannot narrow within: alone in key order, so a hang among the first is TIMEOUT",
          arguments: [(8, 5), (3, 3), (40, 7)])
    func smallBudget(count: Int, left: Int) {
        var sim = Sim()
        let crowd = Sim.crowd(count)
        sim.hangs = [Sim.name(crowd[1])]
        let phase = sim.run(crowd, left: left)
        #expect(Array(sim.calls.prefix(left - 1)) == crowd.prefix(left - 1).map { .alone(Sim.name($0)) })
        #expect(sim.calls.count == left)
        #expect(phase.tests.first { $0.key == crowd[1].key }?.outcome == .timeout)
    }

    @Test("A small budget halving can narrow within: 12 running with 9 processes left, the hang last, is TIMEOUT")
    func smallBudgetNarrows() {
        var sim = Sim()
        let crowd = Sim.crowd(12)
        sim.hangs = [Sim.name(crowd[11])]
        let phase = sim.run(crowd, left: 9)
        #expect(Self.count(phase, .timeout) == 1 && Self.count(phase, .pass) == 11)
        #expect(sim.calls.count == 9 && sim.aloneCalls == 6)
    }

    @Test("A hang in each half: halved once, then alone in key order with what is left of the budget")
    func bothHalvesHang() {
        var sim = Sim()
        let crowd = Sim.crowd(150)
        sim.hangs = [Sim.name(crowd[10]), Sim.name(crowd[90]), Sim.name(crowd[149])]
        let phase = sim.run(crowd)
        let names = crowd.map(Sim.name)
        #expect(Array(sim.calls.prefix(2)) == [.together(Array(names[..<75])), .together(Array(names[75...]))])
        #expect(Array(sim.calls[2..<99]) == names.prefix(97).map { .alone($0) })
        #expect(sim.calls.count == 100)
        #expect(Self.count(phase, .timeout) == 2 && Self.count(phase, .pass) == 95)
        #expect(phase.warnings == [CrashAttribution.notRerunWarning(53, RerunBudget(limit: 100))])
    }

    @Test("A hang that no half shows: every test has its half's outcome, and a warning says the stop is unexplained")
    func notReproduced() {
        var sim = Sim()
        let crowd = Sim.crowd(120)
        let first = TogetherRun(
            tests: crowd.map { test in
                TestRunResult(
                    key: test.key, runnerID: test.runnerID, file: test.file, unresolved: .startedWhenProcessDied
                )
            },
            crashed: false, stopped: true
        )
        let phase = sim.attribute(crowd.map { $0.asRunning() }, first: first, limit: 100)
        #expect(sim.calls.count == 2 && sim.aloneCalls == 0)
        #expect(Self.count(phase, .pass) == 120)
        #expect(phase.warnings == [CrashAttribution.stopNotReproducedWarning(120)])
        #expect(DenyList.violations(in: CrashAttribution.stopNotReproducedWarning(120)).isEmpty)
    }
}
