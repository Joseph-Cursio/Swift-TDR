import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E121 (#48): a hang that needs tests of both halves of a stopped group.
@Suite("EX-9 (E121): tests that hang only together are named and read UNATTRIBUTED")
struct CrashAttributionJointHangTests {
    private typealias Sim = AttributionSimulator

    private static let overtime = ArmSettings(scratchRoot: "/tmp").overtime

    private static func unattributed(_ phase: ChannelPhase) -> [TestKey] {
        phase.tests.filter { $0.outcome == .unattributed }.map(\.key)
    }

    @Test("A pair, one in each half, is found whatever its places are, within 9 stops", arguments: [
        (120, 0, 119), (120, 59, 60), (150, 10, 90), (151, 74, 76), (400, 3, 377), (1_000, 499, 999),
        (1_000, 0, 563), (600, 78, 517),
    ])
    func pair(size: Int, low: Int, high: Int) {
        var sim = Sim()
        let crowd = Sim.crowd(size)
        sim.jointHangs = [[Sim.name(crowd[low]), Sim.name(crowd[high])]]
        let phase = sim.run(crowd, overtime: Self.overtime)
        let keys = [crowd[low].key, crowd[high].key]
        #expect(Self.unattributed(phase) == keys)
        #expect(phase.tests.filter { $0.outcome == .pass }.count == size - 2)
        #expect(phase.warnings == [CrashAttribution.jointHangWarning(size, keys)])
        #expect(sim.calls.count <= 100 && sim.aloneCalls == 0)
        let hung = sim.calls.filter { call in
            if case .together(let names) = call { sim.jointHangs[0].isSubset(of: names) } else { false }
        }
        #expect(hung.count <= 9)
        #expect(phase.overtime.processes == sim.calls.count - 2 && phase.overtime.stops == hung.count)
    }

    @Test("Three tests that hang only all together are named")
    func three() {
        var sim = Sim()
        let crowd = Sim.crowd(150)
        let members = [crowd[4], crowd[70], crowd[140]]
        sim.jointHangs = [Set(members.map(Sim.name))]
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(Self.unattributed(phase) == members.map(\.key))
    }

    @Test("Too few stops to finish: every outcome stands, and the warning names none")
    func stopLimit() {
        var sim = Sim()
        let crowd = Sim.crowd(150)
        sim.jointHangs = [[Sim.name(crowd[10]), Sim.name(crowd[90])]]
        let phase = sim.run(crowd, overtime: RerunOvertime(processes: 300, stops: 3))
        #expect(Self.unattributed(phase).isEmpty)
        #expect(phase.warnings == [CrashAttribution.jointHangNotNarrowedWarning(150)])
        #expect(sim.calls.count > 3)
    }

    /// A stopped first run over `crowd`, all running, that no rerun repeats.
    private static func stopped(_ crowd: [PendingTest]) -> TogetherRun {
        let tests = crowd.map { test in
            TestRunResult(key: test.key, runnerID: test.runnerID, file: test.file, unresolved: .startedWhenProcessDied)
        }
        return TogetherRun(tests: tests, crashed: false, stopped: true)
    }

    @Test("A hang nothing repeats: one more process, and the warning says so")
    func notRepeated() {
        var sim = Sim()
        let crowd = Sim.crowd(120)
        let phase = sim.attribute(
            crowd.map { $0.asRunning() }, first: Self.stopped(crowd), limit: 100, overtime: Self.overtime
        )
        #expect(sim.calls.count == 3 && Self.unattributed(phase).isEmpty)
        #expect(phase.warnings == [CrashAttribution.stopNotRepeatedWarning(120)])
    }

    @Test("A group whose filter needs two processes is not searched")
    func chunks() {
        var sim = Sim()
        let crowd = Sim.crowd(120)
        let phase = sim.attribute(
            crowd.map { $0.asRunning() }, first: Self.stopped(crowd), limit: 100, overtime: Self.overtime
        ) { tests in
            stride(from: 0, to: tests.count, by: 60).map { Array(tests[$0..<min($0 + 60, tests.count)]) }
        }
        #expect(sim.calls.count == 2)
        #expect(phase.warnings == [CrashAttribution.stopNotReproducedWarning(120)])
    }

    @Test("A test that had ended before the stop is part of the search, and keeps the outcome it had", arguments: [
        (150, 20, 101), (151, 140, 3), (500, 499, 0), (900, 0, 899),
    ])
    func endedPartner(size: Int, early: Int, late: Int) {
        var sim = Sim()
        let crowd = Sim.crowd(size)
        sim.jointHangs = [[Sim.name(crowd[early]), Sim.name(crowd[late])]]
        // A tenth of the crowd ends early, one of the pair among them.
        sim.early = Set(crowd.enumerated().filter { $0.offset % 10 == early % 10 }.map { Sim.name($0.element) })
        let running = size - sim.early.count
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(Self.unattributed(phase) == [crowd[late].key])
        #expect(phase.tests.count == running)
        let keys = [crowd[early].key, crowd[late].key].sorted()
        #expect(phase.warnings == [CrashAttribution.jointHangWarning(running, keys)])
        #expect(phase.overtime.stops <= 10)
    }

    @Test("Groups share the stops: the second pair is searched with what the first left")
    func sharedStops() {
        var sim = Sim()
        let crowd = Sim.crowd(240)
        sim.jointHangs = [
            [Sim.name(crowd[3]), Sim.name(crowd[100])], [Sim.name(crowd[130]), Sim.name(crowd[230])],
        ]
        // The first 120 were running; the others had not started.
        let pending = crowd.prefix(120).map { $0.asRunning() } + crowd.suffix(120)
        let first = TogetherRun(tests: Self.stopped(crowd).tests, crashed: false, stopped: true)
        let phase = sim.attribute(pending, first: first, limit: 100, overtime: Self.overtime)
        #expect(phase.overtime.stops <= 10 && phase.warnings.count == 2)
        #expect(phase.warnings.contains(CrashAttribution.jointHangWarning(120, [crowd[3].key, crowd[100].key])))
        #expect(phase.tests.count == 240)
    }

    @Test("A stopped run that wrote no results is searched too, and its warning does not say which tests ran")
    func blindStop() {
        var sim = Sim()
        let crowd = Sim.crowd(150)
        sim.jointHangs = [[Sim.name(crowd[3]), Sim.name(crowd[100])]]
        let phase = sim.attribute(
            crowd.map { $0.asRunning() }, first: TogetherRun(tests: nil, crashed: false, stopped: true), limit: 100,
            overtime: Self.overtime
        )
        let keys = [crowd[3].key, crowd[100].key]
        #expect(Self.unattributed(phase) == keys)
        #expect(phase.warnings == [CrashAttribution.jointHangWarning(150, keys, blind: true)])
        #expect(phase.warnings[0].hasPrefix("150 tests were left without results when the watchdog stopped"))
    }

    @Test("A failure of one of the tests stands; only a pass is withdrawn")
    func failureStands() {
        var sim = Sim()
        let crowd = Sim.crowd(120)
        let (low, high) = (crowd[5], crowd[100])
        sim.jointHangs = [[Sim.name(low), Sim.name(high)]]
        sim.failures = [Sim.name(low)]
        let phase = sim.run(crowd, overtime: Self.overtime)
        #expect(Self.unattributed(phase) == [high.key])
        #expect(phase.tests.first { $0.key == low.key }?.outcome == .fail(site: .assertion))
    }

    @Test("FI-9: the warnings pass the deny list")
    func denyList() {
        let keys = Sim.crowd(2).map(\.key)
        for text in [
            CrashAttribution.stopNotReproducedWarning(120), CrashAttribution.stopNotRepeatedWarning(120),
            CrashAttribution.jointHangWarning(120, keys), CrashAttribution.jointHangNotNarrowedWarning(120),
            CrashAttribution.blindNotReproducedWarning(120), SwiftArmRunner.noXCTestResults,
            CrashAttribution.notRerunWarning(3, RerunBudget(limit: 100, leftAtStart: 7, overtime: 12)),
            SwiftArmRunner.xctestNotRerunWarning(4, RerunBudget(limit: 100, overtime: 300)),
        ] {
            #expect(DenyList.violations(in: text).isEmpty, "\(text)")
        }
        #expect(CrashAttribution.jointHangWarning(120, keys) == "120 tests were running when the watchdog stopped a "
            + "test process, and none was left running when they were rerun in two groups. Rerun together with the "
            + "tests that had ended before the stop, they were stopped again, and so were these 2 by themselves "
            + "(UNATTRIBUTED where only a rerun had passed): "
            + "AppTests.Crowd/t000(), AppTests.Crowd/t001()")
    }
}
