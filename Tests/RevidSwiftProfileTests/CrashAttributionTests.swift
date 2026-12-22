import RevidCore
@testable import RevidSwiftProfile
import Testing

/// E101 without processes: the running tests are the suspects, a crashed group of more than 8 is
/// halved, each suspect runs alone at most once, the pool runs together, everything within the
/// run's rerun processes; CR1 only when every running test of a crashed process was examined.
@Suite("EX-9 (E101): suspects alone or halved, the pool together, within the budget; CR1 when all were examined")
struct CrashAttributionTests {
    private typealias Sim = AttributionSimulator

    private static let traps = Sim.test("traps()", suite: false)

    private static func outcomes(_ phase: ChannelPhase) -> [String: Outcome] {
        Dictionary(uniqueKeysWithValues: phase.tests.compactMap { result in
            result.outcome.map { (result.key.description, $0) }
        })
    }

    private static func count(_ phase: ChannelPhase, _ outcome: Outcome) -> Int {
        phase.tests.filter { $0.outcome == outcome }.count
    }

    @Test("#19 sync: a free trap sorting last among 8 running tests is CRASH; 9 processes; no record")
    func syncTrap() {
        var sim = Sim()
        sim.traps = [Sim.name(Self.traps)]
        sim.model = .sync(width: 7)
        let phase = sim.run(Sim.crowd(199) + [Self.traps])
        #expect(Self.outcomes(phase)[Sim.name(Self.traps)] == .crash)
        #expect(Self.count(phase, .pass) == 199)
        #expect(sim.calls.count == 9 && sim.aloneCalls == 8)
        #expect(phase.reruns == 8 && phase.rerunProcesses == 9)
        #expect(phase.warnings.isEmpty)
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("Async crowd: 160 running, the trap last by key: 10 halves, 5 alone, 1 together")
    func asyncCrowd() {
        var sim = Sim()
        sim.traps = [Sim.name(Self.traps)]
        let phase = sim.run(Sim.crowd(159) + [Self.traps])
        #expect(sim.calls.count == 16)
        #expect(sim.aloneCalls == 5 && sim.togetherCalls == 11)
        #expect(phase.reruns == 5)
        #expect(Self.outcomes(phase)[Sim.name(Self.traps)] == .crash)
        #expect(Self.count(phase, .pass) == 159)
        #expect(phase.unreproducedCrash == nil)
        #expect(phase.warnings.isEmpty)
    }

    @Test("245 pending, 9 sync suspects at hash positions, the trap last by key: halved, at most 15 processes")
    func hashSuspects() {
        var sim = Sim()
        sim.traps = [Sim.name(Self.traps)]
        sim.model = .sync(width: 8)
        let phase = sim.run(Sim.crowd(244) + [Self.traps])
        let first = sim.calls.first
        #expect(first.map { if case .together(let names) = $0 { names.count == 5 } else { false } } == true)
        #expect(Self.outcomes(phase)[Sim.name(Self.traps)] == .crash)
        #expect(Self.count(phase, .pass) == 244)
        #expect(sim.calls.count <= 15)
    }

    @Test("CR1's pair and a test that had not started: 4 processes, the pair UNATTRIBUTED, a record of 2")
    func pair() throws {
        var sim = Sim()
        let (left, right, third) = (Sim.test("a()"), Sim.test("b()"), Sim.test("c()"))
        sim.pairs = [[Sim.name(left), Sim.name(right)]]
        sim.model = .sync(width: 0)
        let phase = sim.run([left, right, third])
        #expect(sim.calls.count == 4)
        #expect(Self.outcomes(phase) == [
            Sim.name(left): .unattributed, Sim.name(right): .unattributed, Sim.name(third): .pass,
        ])
        let record = try #require(phase.unreproducedCrash)
        let both = [left.placed, right.placed]
        #expect(record == UnreproducedCrash(processes: 2, suspects: both, rerunAlone: both))
        #expect(phase.warnings == [CrashAttribution.leftOverWarning(2)])
    }

    @Test("A pair split by halving: every test passes; a record of 1 process, 20 suspects, none alone")
    func pairSplit() throws {
        var sim = Sim()
        let crowd = Sim.crowd(20)
        sim.pairs = [[Sim.name(crowd[0]), Sim.name(crowd[19])]]
        let phase = sim.run(crowd)
        #expect(Self.count(phase, .pass) == 20)
        let record = try #require(phase.unreproducedCrash)
        #expect(record.processes == 1)
        #expect(record.suspects == crowd.map(\.placed))
        #expect(record.rerunAlone.isEmpty)
    }

    @Test("A crash with nothing pending, or with only tests that had not started: a record with no suspects")
    func nothingRunning() throws {
        var sim = Sim()
        let crashed = TogetherRun(tests: [], crashed: true, stopped: false)
        let empty = sim.attribute([], first: crashed, limit: 100)
        #expect(empty.unreproducedCrash == UnreproducedCrash(processes: 1, suspects: [], rerunAlone: []))
        #expect(sim.calls.isEmpty)

        let waiting = Sim.crowd(3)
        let notStarted = sim.attribute(waiting, first: crashed, limit: 100)
        #expect(Self.count(notStarted, .pass) == 3)
        #expect(sim.calls == [.together(waiting.map(Sim.name))])
        let record = try #require(notStarted.unreproducedCrash)
        #expect(record.processes == 1 && record.suspects.isEmpty)
    }

    @Test("#21: limit 4, 6 sync suspects, the trap last: UNATTRIBUTED, W1 for 2, W3 for 2 processes, no record")
    func budgetRunsOut() {
        var sim = Sim()
        sim.traps = [Sim.name(Self.traps)]
        sim.model = .sync(width: 5)
        let phase = sim.run(Sim.crowd(5) + [Self.traps], limit: 4)
        #expect(Self.outcomes(phase)[Sim.name(Self.traps)] == .unattributed)
        #expect(phase.warnings.contains(CrashAttribution.notRerunWarning(2, RerunBudget(limit: 4))))
        #expect(phase.warnings.contains(CrashAttribution.notEvaluatedWarning(2, RerunBudget(limit: 4))))
        #expect(phase.warnings.contains { $0.hasPrefix("CR1 is not evaluated for 2 crashed test processes") })
        #expect(phase.unreproducedCrash == nil)
        #expect(sim.calls.count <= 4)
    }

    @Test("A watchdog stop: the hang is TIMEOUT alone, the rest pass, 4 processes, no record")
    func watchdogStop() {
        var sim = Sim()
        let hang = Sim.test("hangs()")
        sim.hangs = [Sim.name(hang)]
        sim.model = .sync(width: 2)
        let phase = sim.run(Sim.crowd(12) + [hang])
        #expect(Self.outcomes(phase)[Sim.name(hang)] == .timeout)
        #expect(Self.count(phase, .pass) == 12)
        #expect(sim.calls.count == 4)
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("#18's shrink: it finishes alone, is set aside after the stopped pool run, UNATTRIBUTED, W2 for 1")
    func shrink() {
        var sim = Sim()
        let shrinking = Sim.test("shrinks()")
        sim.shrinks = [Sim.name(shrinking)]
        sim.model = .sync(width: 0)
        let phase = sim.run(Sim.crowd(5) + [shrinking])
        #expect(Self.outcomes(phase)[Sim.name(shrinking)] == .unattributed)
        #expect(Self.count(phase, .pass) == 5)
        #expect(phase.warnings == [CrashAttribution.leftOverWarning(1)])
        #expect(sim.calls.filter { $0 == .alone(Sim.name(shrinking)) }.count == 1)
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("A blind first run: 99 alone in key order, then 1 together; W1b for 51; no record, no halving")
    func blind() {
        var sim = Sim()
        let crowd = Sim.crowd(150).map { $0.asRunning() }
        let phase = sim.attribute(
            Array(crowd.reversed()), first: TogetherRun(tests: nil, crashed: false, stopped: false), limit: 100
        )
        #expect(Array(sim.calls.prefix(99)) == crowd.prefix(99).map { .alone(Sim.name($0)) })
        #expect(sim.calls.count == 100)
        #expect(sim.calls.last == .together(crowd.prefix(99).map(Sim.name)))
        #expect(phase.warnings == [CrashAttribution.blindNotRerunWarning(51, RerunBudget(limit: 100))])
        #expect(phase.unreproducedCrash == nil)
        #expect(Self.count(phase, .unattributed) == 51)
    }

    @Test("A test the watchdog stops alone is TIMEOUT, with the timed-out message")
    func timedOutAlone() {
        let message = SwiftArmRunner.timedOutAlone(60)
        let timeout = CellResult(outcome: .timeout, issues: [IssueEvidence(location: nil, message: message)])
        let test = Sim.test("a()").asRunning()
        let start = AttributionState(
            [test], first: TogetherRun(tests: nil, crashed: false, stopped: true), processLimit: 100, splitAbove: 8
        )
        let phase = CrashAttribution.attribute(
            start, split: { [$0] }, alone: { _ in .timedOut(timeout) },
            together: { _ in
                Issue.record("nothing survives to run together")
                return TogetherRun(tests: [], crashed: false, stopped: false)
            }
        )
        #expect(phase.tests.map(\.outcome) == [.timeout])
        #expect(phase.tests.first?.cell?.issues.first?.message
            == "the test showed no progress for 60 s while it ran alone and was stopped (EX-9, SW-20)")
    }
}
