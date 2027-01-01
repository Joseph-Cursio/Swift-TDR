import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E101's budget at its edges: the process kept for the pool serves the suspects never run alone when
/// the pool is empty, and halving needs both halves' chunks plus that process.
@Suite("EX-9 (E101): the kept process and halving within the budget")
struct CrashAttributionBudgetTests {
    private typealias Sim = AttributionSimulator

    private static func count(_ phase: ChannelPhase, _ outcome: Outcome) -> Int {
        phase.tests.filter { $0.outcome == outcome }.count
    }

    /// Chunks of at most `size` tests.
    private static func chunks(of size: Int) -> ([PendingTest]) -> [[PendingTest]] {
        { tests in stride(from: 0, to: tests.count, by: size).map { Array(tests[$0..<min($0 + size, tests.count)]) } }
    }

    @Test("With the pool empty, the suspects never run alone run together in the kept process and pass")
    func keptProcessServesNotRerun() {
        var sim = Sim()
        let crowd = Sim.crowd(32)
        sim.traps = [Sim.name(crowd[24])]
        let phase = sim.run(crowd, limit: 8)
        // Halves 16/16, 8/8 and 4/4, then t024 alone (CRASH) with one process left: t025 to t027 together.
        #expect(sim.calls.count == 8 && sim.aloneCalls == 1)
        #expect(sim.calls.last == .together(crowd[25...27].map(Sim.name)))
        #expect(phase.tests.first { $0.key == crowd[24].key }?.outcome == .crash)
        #expect(Self.count(phase, .pass) == 31)
        #expect(phase.warnings.isEmpty)
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("Suspects never run alone that crash together stay UNATTRIBUTED, and that run is one more unexamined process")
    func notRerunCrashTogether() {
        var sim = Sim()
        let crowd = Sim.crowd(32)
        sim.traps = [Sim.name(crowd[24]), Sim.name(crowd[26])]
        let phase = sim.run(crowd, limit: 8)
        #expect(sim.calls.count == 8)
        #expect(Self.count(phase, .unattributed) == 3 && Self.count(phase, .crash) == 1)
        let budget = RerunBudget(limit: 8)
        #expect(phase.warnings == [
            CrashAttribution.notRerunWarning(3, budget), CrashAttribution.notEvaluatedWarning(1, budget),
        ])
        #expect(phase.unreproducedCrash == nil)
    }

    @Test("Halving needs both halves' chunks and the kept process; otherwise the suspects run alone")
    func halvingCountsChunks() {
        let crowd = Sim.crowd(54)
        var refused = Sim()
        refused.traps = [Sim.name(crowd[27])]
        let first = refused.outcome(crowd)
        // Each half of 27 needs 2 chunks of 14: 4 + 1 processes, more than the 4 left.
        let phase = refused.attribute(first.pending, first: first.run, limit: 4, split: Self.chunks(of: 14))
        let names = crowd.prefix(3).map(Sim.name)
        #expect(refused.calls == names.map { .alone($0) } + [.together(names)])
        #expect(Self.count(phase, .pass) == 3 && Self.count(phase, .unattributed) == 51)
        let budget = RerunBudget(limit: 4)
        #expect(phase.warnings == [
            CrashAttribution.notRerunWarning(51, budget), CrashAttribution.notEvaluatedWarning(1, budget),
        ])

        // With 5 left the four chunks are run.
        var halved = Sim()
        halved.traps = [Sim.name(crowd[27])]
        _ = halved.attribute(first.pending, first: first.run, limit: 5, split: Self.chunks(of: 14))
        #expect(halved.calls.prefix(4).allSatisfy { if case .together = $0 { true } else { false } })
    }
}
