import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E121 (#48): overtime for the suspects of a hung run the budget did not reach, and halving a run with no results.
@Suite("EX-9 (E121): overtime after a hang, and runs that wrote no results")
struct CrashAttributionOvertimeTests {
    private typealias Sim = AttributionSimulator

    private static let overtime = ArmSettings(scratchRoot: "/tmp").overtime

    private static func count(_ phase: ChannelPhase, _ outcome: Outcome) -> Int {
        phase.tests.filter { $0.outcome == outcome }.count
    }

    private static func outcome(_ phase: ChannelPhase, _ test: PendingTest) -> Outcome? {
        phase.tests.first { $0.key == test.key }?.outcome
    }

    @Test("150 running, hangs in both halves and past the budget: every hang is TIMEOUT, the rest pass")
    func hangsInBothHalves() {
        var sim = Sim()
        let crowd = Sim.crowd(150)
        sim.hangs = [Sim.name(crowd[10]), Sim.name(crowd[90]), Sim.name(crowd[149])]
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(sim.hangs.count == 3 && Self.count(phase, .timeout) == 3 && Self.count(phase, .pass) == 147)
        // The budget as before (2 halves, 97 alone, the pool), then the 53 left together, alone, and together.
        #expect(sim.calls.count == 100 + 1 + 53 + 1)
        #expect(phase.overtime == RerunOvertime(processes: 55, stops: 2))
        #expect(phase.warnings.isEmpty)
    }

    @Test("Every hang found within the budget: one process of overtime gives the others their outcomes")
    func restTogether() {
        var sim = Sim()
        let crowd = Sim.crowd(150)
        sim.hangs = [Sim.name(crowd[10]), Sim.name(crowd[90])]
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(sim.calls.count == 101 && phase.overtime == RerunOvertime(processes: 1, stops: 0))
        #expect(Self.count(phase, .timeout) == 2 && Self.count(phase, .pass) == 148)
    }

    @Test("Overtime ends at its last stop: the tests that finished alone still get their outcomes, the rest a warning")
    func stopLimit() {
        var sim = Sim()
        let crowd = Sim.crowd(200)
        sim.hangs = Set(crowd.suffix(60).map(Sim.name) + [Sim.name(crowd[0])])
        let phase = sim.run(crowd, overtime: RerunOvertime(processes: 300, stops: 4))
        #expect(phase.overtime.stops <= 5)
        #expect(Self.count(phase, .pass) == 139)
        // One stop is the 103 left together, three are hangs alone.
        #expect(Self.count(phase, .timeout) == 4)
        #expect(phase.warnings == [
            CrashAttribution.notRerunWarning(57, RerunBudget(limit: 100, overtime: phase.overtime.processes)),
        ])
    }

    @Test("A crowd that only crashes gets no overtime")
    func crashes() {
        var sim = Sim()
        let crowd = Sim.crowd(32)
        sim.traps = [Sim.name(crowd[24]), Sim.name(crowd[26])]
        let phase = sim.run(crowd, limit: 8, overtime: Self.overtime)
        #expect(sim.calls.count == 8 && phase.overtime == .zero)
        #expect(Self.count(phase, .unattributed) == 3)
    }

    @Test("A later batch with no budget left starts in overtime, its waiting tests included", arguments: [0, 1])
    func laterBatch(left: Int) {
        var sim = Sim()
        sim.model = .sync(width: 3)
        let crowd = Sim.crowd(20)
        sim.hangs = [Sim.name(crowd[7])]
        let phase = sim.run(crowd, left: left, overtime: Self.overtime)
        #expect(Self.outcome(phase, crowd[7]) == .timeout)
        #expect(Self.count(phase, .pass) == 19)
        #expect(phase.warnings.isEmpty)
    }

    @Test("Tests of a second target that got no process run in overtime, whatever stops them", arguments: [true, false])
    func secondTarget(hangs: Bool) {
        var sim = Sim()
        sim.model = .sync(width: 6)
        let crowd = Sim.crowd(200)
        let last = Sim.name(crowd[150])
        sim.hangs = [Sim.name(crowd[10]), Sim.name(crowd[90])]
        if hangs { sim.hangs.insert(last) } else { sim.traps = [last] }
        // The first target's 120 were running; the second's 80 had not started.
        let pending = crowd.prefix(120).map { $0.asRunning() } + crowd.suffix(80)
        let phase = sim.attribute(
            pending, first: TogetherRun(tests: [], crashed: false, stopped: true), limit: 100, overtime: Self.overtime
        )
        #expect(Self.outcome(phase, crowd[150]) == (hangs ? .timeout : .crash))
        // A stopped run sets aside the tests running in it that had finished alone (#18), at most the 6 beside it.
        #expect(Self.count(phase, .pass) >= (hangs ? 191 : 197))
        let left = phase.tests.filter { $0.outcome == .unattributed }.map(\.key)
        #expect(left.allSatisfy { $0 < crowd[120].key })
    }

    @Test("Chunks the budget had no process for run in overtime")
    func chunks() {
        var sim = Sim()
        let crowd = Sim.crowd(150)
        let waiting = (0..<250).map { Sim.test("w\(1_000 + $0)()") }
        sim.hangs = [Sim.name(crowd[10]), Sim.name(crowd[90])]
        let pending = crowd.map { $0.asRunning() } + waiting
        let phase = sim.attribute(
            pending, first: TogetherRun(tests: [], crashed: false, stopped: true), limit: 100, overtime: Self.overtime
        ) { tests in
            stride(from: 0, to: tests.count, by: 100).map { Array(tests[$0..<min($0 + 100, tests.count)]) }
        }
        #expect(Self.count(phase, .timeout) == 2 && Self.count(phase, .pass) == 398)
    }

    @Test("A later batch stopped before any test started, with no budget left, runs in overtime")
    func laterBatchNotStarted() {
        var sim = Sim()
        let crowd = Sim.crowd(20)
        let phase = sim.attribute(
            crowd, first: TogetherRun(tests: [], crashed: false, stopped: true), limit: 100, left: 0,
            overtime: Self.overtime
        )
        #expect(sim.calls.count == 1 && Self.count(phase, .pass) == 20)
    }

    @Test("A run with no results over the budget is halved: the test that hangs is TIMEOUT, the rest pass")
    func blindHang() {
        var sim = Sim()
        let crowd = Sim.crowd(1_000)
        sim.hangs = [Sim.name(crowd[640])]
        let phase = sim.attribute(
            crowd.map { $0.asRunning() }, first: TogetherRun(tests: nil, crashed: false, stopped: true), limit: 100
        )
        #expect(Self.outcome(phase, crowd[640]) == .timeout)
        #expect(Self.count(phase, .pass) == 999)
        #expect(sim.calls.count <= 100 && phase.warnings.isEmpty)
    }

    @Test("A test that finishes alone but keeps its process from writing results: only it is UNATTRIBUTED")
    func mute() {
        var sim = Sim()
        let crowd = Sim.crowd(400)
        sim.mutes = [Sim.name(crowd[300])]
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(sim.calls.count <= 100)
        #expect(Self.count(phase, .pass) == 399)
        #expect(phase.tests.filter { $0.outcome == .unattributed }.map(\.key) == [crowd[300].key])
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("However much of the budget went on alone runs, only the test that keeps results from being written is left",
          arguments: [80, 95, 97, 98, 99, 100, 101, 150, 190, 194])
    func muteWithinBudget(size: Int) {
        var sim = Sim()
        let crowd = Sim.crowd(size)
        sim.mutes = [Sim.name(crowd[size - 1])]
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(phase.tests.filter { $0.outcome == .unattributed }.map(\.key) == [crowd[size - 1].key])
        #expect(Self.count(phase, .pass) == size - 1)
    }

    @Test("A hang or a trap beside it: tests that finished alone are not set aside", arguments: [true, false])
    func muteBesideCulprit(hangs: Bool) {
        var sim = Sim()
        sim.model = .sync(width: 20)
        let crowd = Sim.crowd(120)
        if hangs { sim.hangs = [Sim.name(crowd[23])] } else { sim.traps = [Sim.name(crowd[23])] }
        sim.mutes = [Sim.name(crowd[100])]
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(Self.outcome(phase, crowd[23]) == (hangs ? .timeout : .crash))
        #expect(Self.count(phase, .pass) == 118)
    }

    @Test("A hang that only an alone rerun shows opens overtime too")
    func hangSeenAlone() {
        var sim = Sim()
        let crowd = Sim.crowd(120)
        sim.traps = Set(crowd.enumerated().filter { $0.offset.isMultiple(of: 2) }.map { Sim.name($0.element) })
        sim.hangs = [Sim.name(crowd[5])]
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(Self.count(phase, .crash) == 60 && Self.count(phase, .timeout) == 1 && Self.count(phase, .pass) == 59)
    }

    @Test("No results from the first run only: two groups give every outcome, with a warning")
    func blindOnce() {
        var sim = Sim()
        let crowd = Sim.crowd(150).map { $0.asRunning() }
        let phase = sim.attribute(crowd, first: TogetherRun(tests: nil, crashed: false, stopped: false), limit: 100)
        #expect(sim.calls.count == 2 && Self.count(phase, .pass) == 150)
        #expect(phase.warnings == [CrashAttribution.blindNotReproducedWarning(150)])
    }

    @Test("No run ever writes results: two halves are tried, then each test alone, bounded by budget and overtime")
    func alwaysBlind() {
        var sim = Sim()
        let crowd = Sim.crowd(1_000)
        sim.mutes = Set(crowd.map(Sim.name))
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(sim.calls.count <= 400)
        #expect(Self.count(phase, .unattributed) == 1_000)
    }

    @Test("The bound: never more than budget and overtime, one result per test, whatever hangs", arguments: [
        1, 7, 60, 150,
    ], [120, 150, 420, 900])
    func bound(hangs: Int, size: Int) {
        for model in [Sim.Model.async, .sync(width: 12), .window(width: 18)] {
            var sim = Sim()
            sim.model = model
            let crowd = Sim.crowd(size)
            let hashed = crowd.map(Sim.name).sorted { (Sim.hash($0), $0) < (Sim.hash($1), $1) }
            sim.hangs = Set(hashed.prefix(hangs))
            let pending = sim.outcome(crowd).pending
            let phase = sim.run(crowd, overtime: Self.overtime)
            #expect(sim.calls.count <= 400 && phase.rerunProcesses == sim.calls.count)
            #expect(phase.overtime.processes <= 300 && phase.overtime.stops <= 11)
            #expect(phase.tests.count == pending.count)
            #expect(Set(phase.tests.map(\.runnerID)).count == pending.count)
            var reversed = sim
            reversed = Sim(hangs: sim.hangs, model: model)
            let first = reversed.outcome(crowd)
            let again = reversed.attribute(
                Array(first.pending.reversed()), first: first.run, limit: 100, overtime: Self.overtime
            )
            #expect(again.tests == phase.tests && again.warnings == phase.warnings && reversed.calls == sim.calls)
        }
    }
}
