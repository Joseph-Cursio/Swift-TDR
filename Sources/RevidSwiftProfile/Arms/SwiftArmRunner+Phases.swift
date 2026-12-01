import RevidCore

/// EX-9: each channel's full run, then one-per-process reruns of what it left unresolved.
extension SwiftArmRunner {
    /// The message on a CRASH cell whose process died with the test running alone.
    static let crashedAlone = "the test's process died while it ran alone (EX-9)"
    /// The message on a TIMEOUT cell.
    static func timedOutAlone(_ seconds: Double) -> String {
        "the test showed no progress for \(Int(seconds)) s while it ran alone and was stopped (EX-9, SW-20)"
    }

    /// Swift Testing: one in-process parallel run, then EX-9 for the tests a dead or stopped
    /// process left unresolved.
    /// `filter` is one batch of a selection (EX-2), or `nil` for the whole tree; `candidates`
    /// are the entries the run may report, rerun alone when it produced no reading.
    mutating func runSwiftTesting(filter: String?, candidates: [InventoryEntry]) -> ChannelPhase {
        let run = swiftTestingRun(filters: filter.map { [$0] } ?? [])
        var phase = ChannelPhase(warnings: run.warnings)
        let pending: [PendingTest]
        if let reading = run.reading {
            phase.tests = reading.tests.filter { $0.cell != nil }
            pending = reading.unresolved.map(PendingTest.init)
        } else {
            phase.warnings.append("no Swift Testing results: every Swift Testing test is rerun alone")
            pending = candidates.map(PendingTest.init)
        }
        guard !pending.isEmpty else {
            return phase
        }
        let crashedProcess = !run.outcome.timedOut
            && (run.reading?.processes.contains { !$0.completed } ?? !run.outcome.termination.succeeded)
        let isolated = isolateSwiftTesting(pending)
        phase.tests += isolated.tests
        phase.warnings += isolated.warnings
        phase.reruns = isolated.reruns
        phase.unreproducedCrash = crashedProcess && !isolated.tests.contains { $0.outcome == .crash }
        return phase
    }

    /// EX-9 for Swift Testing: each pending test alone (CRASH when its process dies, TIMEOUT when
    /// the watchdog stops it); the others then run together once more, in the arm's own process
    /// model, for a real outcome; what still has none is UNATTRIBUTED.
    mutating func isolateSwiftTesting(_ pending: [PendingTest]) -> ChannelPhase {
        var phase = ChannelPhase()
        let limited = Array(pending.prefix(settings.isolatedRerunLimit))
        let overflow = pending.dropFirst(settings.isolatedRerunLimit)
        if !overflow.isEmpty {
            phase.warnings.append("\(overflow.count) tests left without an outcome were not rerun "
                + "(limit \(settings.isolatedRerunLimit)): UNATTRIBUTED")
        }
        phase.tests += overflow.map { $0.result(CellResult(outcome: .unattributed)) }

        var survivors: [PendingTest] = []
        for test in limited {
            phase.reruns += 1
            switch runAlone(test, framework: Self.swiftTesting) {
            case .timedOut(let cell), .crashed(let cell):
                phase.tests.append(test.result(cell))

            case .finished:
                survivors.append(test)
            }
        }
        guard !survivors.isEmpty else {
            return phase
        }
        let together = swiftTestingRun(filters: survivors.map(SwiftTestFilter.swiftTesting))
        for test in survivors {
            let cell = together.result(for: test)?.cell ?? CellResult(outcome: .unattributed)
            phase.tests.append(test.result(cell))
        }
        return phase
    }

    /// XCTest: one `--parallel` run (each test in its own process, so a trap is attributed
    /// already), then EX-9 for what the watchdog stopped or what has no xUnit result.
    mutating func runXCTest(filter: String?, candidates: [InventoryEntry]) -> ChannelPhase {
        let run = xctestRun(filters: filter.map { [$0] } ?? [])
        var phase = ChannelPhase(warnings: run.warnings)
        var pending: [PendingTest] = []
        if let reading = run.reading {
            for test in reading.tests {
                // A test the watchdog stopped reads "ended without a test result": rerun it alone.
                let stopped = run.outcome.timedOut && test.cell?.outcome == .crash
                    && test.cell?.issues.first?.message == XCTestResultReader.endedWithoutResult
                if stopped {
                    pending.append(PendingTest(test))
                } else {
                    phase.tests.append(test)
                }
            }
        } else {
            phase.warnings.append("no XCTest results: every XCTest test is rerun alone")
            pending = candidates.map(PendingTest.init)
        }
        for test in pending.prefix(settings.isolatedRerunLimit) {
            phase.reruns += 1
            phase.tests.append(test.result(runAlone(test, framework: Self.xctest).cell))
        }
        let overflow = pending.dropFirst(settings.isolatedRerunLimit)
        if !overflow.isEmpty {
            phase.warnings.append("\(overflow.count) XCTest tests left without an outcome were not rerun "
                + "(limit \(settings.isolatedRerunLimit)): UNATTRIBUTED")
        }
        phase.tests += overflow.map { $0.result(CellResult(outcome: .unattributed)) }
        return phase
    }

    /// Runs `test` alone in a fresh process of its channel. The process dying with the test
    /// unresolved, or failing before the channel reported it, is a CRASH for both frameworks.
    mutating func runAlone(_ test: PendingTest, framework: String) -> AloneRun {
        let run = framework == Self.xctest
            ? xctestRun(filters: [SwiftTestFilter.xctest(test.key)])
            : swiftTestingRun(filters: [SwiftTestFilter.swiftTesting(test)])
        if run.outcome.timedOut {
            let issue = IssueEvidence(location: nil, message: Self.timedOutAlone(settings.watchdog))
            return .timedOut(CellResult(outcome: .timeout, issues: [issue], log: run.logTail))
        }
        let result = run.result(for: test)
        if result?.unresolved != nil || (result == nil && !run.outcome.termination.succeeded) {
            let issue = IssueEvidence(location: nil, message: Self.crashedAlone)
            return .crashed(CellResult(outcome: .crash, issues: [issue], log: run.logTail))
        }
        return .finished(result?.cell)
    }
}
