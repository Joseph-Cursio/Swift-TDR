import RevidCore
@testable import RevidSwiftProfile
import Testing

/// EX-9 without processes: CRASH for a test whose process dies alone, TIMEOUT for one the
/// watchdog stops alone, real outcomes for the rest, UNATTRIBUTED for what still has none, and
/// CR1 when the crash came only from tests running together.
@Suite("EX-9: isolated reruns attribute CRASH, TIMEOUT and UNATTRIBUTED; CR1 when nothing crashes alone")
struct CrashAttributionTests {
    private static func pending(_ name: String) -> PendingTest {
        PendingTest(TestRunResult(
            key: TestKey(module: "AppTests", suitePath: [], name: name),
            runnerID: "AppTests.\(name)", file: "Tests/AppTests/T.swift",
            unresolved: .startedWhenProcessDied
        ))
    }

    private static func passed(_ test: PendingTest) -> TestRunResult {
        test.result(CellResult(outcome: .pass))
    }

    private static let tests = ["a()", "b()", "c()"].map(pending)

    private static func outcomes(_ phase: ChannelPhase) -> [String: Outcome?] {
        Dictionary(uniqueKeysWithValues: phase.tests.map { ($0.key.name, $0.outcome) })
    }

    @Test("CR1: a crashed process whose tests all pass alone and together keeps real outcomes")
    func unreproducedCrash() {
        let phase = CrashAttribution.isolate(
            Self.tests, limit: 100, alone: { _ in .finished(CellResult(outcome: .pass)) },
            together: { $0.map(Self.passed) }
        )
        #expect(Self.outcomes(phase) == ["a()": .pass, "b()": .pass, "c()": .pass])
        #expect(phase.reruns == 3)
        #expect(CrashAttribution.unreproducedCrash(crashedProcess: true, isolated: phase.tests))
        #expect(!CrashAttribution.unreproducedCrash(crashedProcess: false, isolated: phase.tests))
    }

    @Test("A test whose process dies alone is CRASH; its neighbours take the together outcomes; no CR1")
    func crashedAlone() {
        let crash = CellResult(
            outcome: .crash, issues: [IssueEvidence(location: nil, message: SwiftArmRunner.crashedAlone)]
        )
        var together: [String] = []
        let phase = CrashAttribution.isolate(
            Self.tests, limit: 100,
            alone: { $0.key.name == "b()" ? .crashed(crash) : .finished(nil) },
            together: { survivors in
                together = survivors.map(\.key.name)
                return survivors.map(Self.passed)
            }
        )
        #expect(together == ["a()", "c()"])
        #expect(Self.outcomes(phase) == ["a()": .pass, "b()": .crash, "c()": .pass])
        #expect(phase.tests.first { $0.key.name == "b()" }?.cell == crash)
        #expect(!CrashAttribution.unreproducedCrash(crashedProcess: true, isolated: phase.tests))
    }

    @Test("A test the watchdog stops alone is TIMEOUT, with the timed-out message")
    func timedOutAlone() {
        let message = SwiftArmRunner.timedOutAlone(60)
        let timeout = CellResult(outcome: .timeout, issues: [IssueEvidence(location: nil, message: message)])
        let phase = CrashAttribution.isolate(
            [Self.pending("a()")], limit: 100, alone: { _ in .timedOut(timeout) },
            together: { _ in
                Issue.record("nothing survives to run together")
                return []
            }
        )
        #expect(Self.outcomes(phase) == ["a()": .timeout])
        #expect(phase.tests.first?.cell?.issues.first?.message
            == "the test showed no progress for 60 s while it ran alone and was stopped (EX-9, SW-20)")
    }

    @Test("A survivor the together run does not report is UNATTRIBUTED")
    func missingTogether() {
        let phase = CrashAttribution.isolate(
            Self.tests, limit: 100, alone: { _ in .finished(nil) },
            together: { survivors in survivors.filter { $0.key.name != "c()" }.map(Self.passed) }
        )
        #expect(Self.outcomes(phase) == ["a()": .pass, "b()": .pass, "c()": .unattributed])
    }

    @Test("Pending tests past the limit are not rerun: UNATTRIBUTED, with the limit warning")
    func overLimit() {
        var alone: [String] = []
        let phase = CrashAttribution.isolate(
            Self.tests, limit: 1,
            alone: { test in
                alone.append(test.key.name)
                return .finished(nil)
            },
            together: { $0.map(Self.passed) }
        )
        #expect(alone == ["a()"])
        #expect(phase.reruns == 1)
        #expect(Self.outcomes(phase) == ["a()": .pass, "b()": .unattributed, "c()": .unattributed])
        #expect(phase.warnings == ["2 tests left without an outcome were not rerun (limit 1): UNATTRIBUTED"])
    }
}
