import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E101's properties without processes: the budget bounds the processes, every pending test gets one
/// result, the order of the input does not matter (NFR-1), chunks count as processes; the warnings pass
/// the deny list, records merge, and chunked filters fit.
@Suite("EX-9 (E101): the budget, NFR-1, chunks, warnings and records")
struct CrashAttributionPropertyTests {
    private typealias Sim = AttributionSimulator

    private static let traps = Sim.test("traps()", suite: false)

    private static func count(_ phase: ChannelPhase, _ outcome: Outcome) -> Int {
        phase.tests.filter { $0.outcome == outcome }.count
    }

    /// The six start shapes of the bound test.
    private static func scenario(_ index: Int) -> (sim: Sim, start: (pending: [PendingTest], run: TogetherRun)) {
        var sim = Sim()
        let crowd = Sim.crowd(40)
        switch index {
        case 0:
            sim.traps = [Sim.name(Self.traps)]
            sim.model = .sync(width: 7)

        case 1:
            sim.traps = [Sim.name(Self.traps)]

        case 2:
            sim.pairs = [[Sim.name(crowd[0]), Sim.name(crowd[1])]]
            sim.model = .sync(width: 0)

        case 3:
            sim.hangs = [Sim.name(crowd[3])]
            sim.model = .sync(width: 2)

        case 4:
            let pending = (crowd + [Self.traps]).map { $0.asRunning() }
            sim.traps = [Sim.name(Self.traps)]
            return (sim, (pending, TogetherRun(tests: nil, crashed: false, stopped: false)))

        case 5:
            sim.traps = [Sim.name(Self.traps), Sim.name(crowd[10]), Sim.name(crowd[12])]
            sim.model = .window(width: 6)

        default:
            break
        }
        return (sim, sim.outcome(crowd + [Self.traps]))
    }

    @Test("The bound: never more processes than the limit; one result per pending test; reruns are the alone runs",
          arguments: [2, 3, 9, 100], 0..<6)
    func bound(limit: Int, model: Int) {
        let scenario = Self.scenario(model)
        let pending = scenario.start.pending
        var sim = scenario.sim
        let phase = sim.attribute(pending, first: scenario.start.run, limit: limit)
        #expect(sim.calls.count <= limit)
        #expect(phase.rerunProcesses == sim.calls.count)
        #expect(phase.reruns == sim.aloneCalls)
        #expect(phase.tests.count == pending.count)
        #expect(Set(phase.tests.map(\.runnerID)) == Set(pending.map(\.runnerID)))
        #expect(phase.tests.allSatisfy { $0.cell != nil })
    }

    @Test("NFR-1: reversed or shuffled pending tests give the same phase and the same calls", arguments: 0..<6)
    func order(model: Int) {
        let (start, (pending, first)) = Self.scenario(model)
        let orders = [
            pending, Array(pending.reversed()),
            pending.sorted { (Sim.hash($0.runnerID), $0.runnerID) < (Sim.hash($1.runnerID), $1.runnerID) },
        ]
        var phases: [ChannelPhase] = []
        var calls: [[Sim.Call]] = []
        for order in orders {
            var sim = start
            phases.append(sim.attribute(order, first: first, limit: 100))
            calls.append(sim.calls)
        }
        for (phase, call) in zip(phases.dropFirst(), calls.dropFirst()) {
            #expect(call == calls[0])
            #expect(phase.tests == phases[0].tests)
            #expect(phase.warnings == phases[0].warnings)
            #expect(phase.reruns == phases[0].reruns && phase.rerunProcesses == phases[0].rerunProcesses)
            #expect(phase.unreproducedCrash == phases[0].unreproducedCrash)
        }
    }

    @Test("Each chunk `split` gives is one process")
    func chunks() {
        var sim = Sim()
        let hang = Sim.test("hangs()")
        sim.hangs = [Sim.name(hang)]
        sim.model = .sync(width: 2)
        let first = sim.outcome(Sim.crowd(12) + [hang])
        let phase = sim.attribute(first.pending, first: first.run, limit: 100) { tests in
            stride(from: 0, to: tests.count, by: 2).map { Array(tests[$0..<min($0 + 2, tests.count)]) }
        }
        #expect(sim.aloneCalls == 3)
        #expect(sim.togetherCalls == 6)
        #expect(sim.calls.allSatisfy { if case .together(let names) = $0 { names.count <= 2 } else { true } })
        #expect(phase.rerunProcesses == 9)
        #expect(Self.count(phase, .pass) == 12)
    }

    @Test("FI-9: every EX-9 warning passes the deny list")
    func denyList() {
        let reduced = RerunBudget(limit: 100, leftAtStart: 7)
        let templates = [
            CrashAttribution.notRerunWarning(2, RerunBudget(limit: 100)), CrashAttribution.notRerunWarning(2, reduced),
            CrashAttribution.blindNotRerunWarning(3, RerunBudget(limit: 100)),
            CrashAttribution.blindNotRerunWarning(3, reduced),
            CrashAttribution.leftOverWarning(4), CrashAttribution.leftOverWarning(4, reduced),
            CrashAttribution.notEvaluatedWarning(5, RerunBudget(limit: 100)),
            CrashAttribution.notEvaluatedWarning(5, reduced),
            SwiftArmRunner.noSwiftTestingResults, SwiftArmRunner.crashedAlone, SwiftArmRunner.timedOutAlone(120),
        ]
        for template in templates {
            #expect(DenyList.violations(in: template).isEmpty, "\(template)")
        }
    }

    @Test("ChannelPhase.absorb merges the records and sums the counters")
    func absorb() {
        let (left, right) = (Sim.test("a()").placed, Sim.test("b()").placed)
        var phase = ChannelPhase(reruns: 1, rerunProcesses: 2)
        phase.unreproducedCrash = UnreproducedCrash(processes: 1, suspects: [left], rerunAlone: [left])
        var other = ChannelPhase(reruns: 3, rerunProcesses: 4)
        other.unreproducedCrash = UnreproducedCrash(processes: 1, suspects: [right], rerunAlone: [])
        phase.absorb(other)
        #expect(phase.unreproducedCrash == UnreproducedCrash(processes: 2, suspects: [left, right], rerunAlone: [left]))
        #expect(phase.reruns == 4 && phase.rerunProcesses == 6)
        var none = ChannelPhase()
        none.absorb(ChannelPhase())
        #expect(none.unreproducedCrash == nil)
    }

    @Test("Chunks keep order and fit the byte limit; the matcher finds results as match(_:in:) does")
    func filterChunks() {
        let crowd = Sim.crowd(5)
        let size = SwiftTestFilter.swiftTesting(crowd[0]).utf8.count
        let chunks = SwiftTestFilter.chunks(crowd, limit: 2 * size + 1)
        #expect(chunks.map(\.count) == [2, 2, 1])
        #expect(chunks.flatMap(\.self).map(\.runnerID) == crowd.map(\.runnerID))
        #expect(SwiftTestFilter.chunks([]).isEmpty)
        let results = crowd.map { $0.result(CellResult(outcome: .pass)) }
        let match = SwiftTestRun.matcher(results)
        for test in crowd {
            #expect(match(test) == SwiftTestRun.match(test, in: results))
        }
        var moved = crowd[2]
        moved.runnerID = "elsewhere"
        #expect(match(moved)?.runnerID == crowd[2].runnerID)
    }
}
