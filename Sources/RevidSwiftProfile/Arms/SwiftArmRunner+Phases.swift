import RevidCore

/// EX-9: each channel's full run, then reruns of what it left unresolved (E101 for Swift Testing).
extension SwiftArmRunner {
    /// The message on a CRASH cell whose process died with the test running alone.
    static let crashedAlone = "the test's process died while it ran alone (EX-9)"
    /// The message on a TIMEOUT cell.
    static func timedOutAlone(_ seconds: Double) -> String {
        "the test showed no progress for \(Int(seconds)) s while it ran alone and was stopped (EX-9, SW-20)"
    }

    /// E101: a crashed run: it has a reading, the watchdog did not stop it, and some process
    /// segment is incomplete. A stopped run and a run with no reading are not crashed.
    static func crashed(_ run: SwiftTestRun) -> Bool {
        !run.outcome.timedOut && run.reading?.processes.contains { !$0.completed } == true
    }

    /// Swift Testing: one in-process parallel run, then EX-9's reruns (E101,
    /// ``CrashAttribution/attribute(_:split:alone:together:)``) for the tests a dead or stopped
    /// process left unresolved, within the run's remaining rerun processes.
    /// `filter` is one batch of a selection (EX-2), or `nil` for the whole tree; `candidates`
    /// are the entries the run may report, every one a suspect when it produced no reading; after a stop, those of a
    /// module no process listed in full wait as not started (E111, ``unlistedAfterStop(_:reading:)``).
    mutating func runSwiftTesting(filter: String?, candidates: [InventoryEntry]) -> ChannelPhase {
        let run = swiftTestingRun(filters: filter.map { [$0] } ?? [])
        var phase = ChannelPhase(warnings: run.warnings)
        let pending: [PendingTest]
        if let reading = run.reading {
            phase.tests = reading.tests.filter { $0.cell != nil }
            let unlisted = run.outcome.timedOut ? Self.unlistedAfterStop(candidates, reading: reading) : []
            pending = reading.unresolved.map { PendingTest($0) } + unlisted
        } else {
            phase.warnings.append(Self.noSwiftTestingResults)
            pending = candidates.map { PendingTest($0).asRunning() }
        }
        guard !pending.isEmpty || Self.crashed(run) else {
            return phase
        }
        let previous = activity
        activity = .rerun
        let start = AttributionState(
            pending, first: TogetherRun(run), processLimit: max(2, settings.rerunProcessLimit),
            splitAbove: settings.rerunSplitAbove, left: rerunProcessesLeft
        )
        let attributed = CrashAttribution.attribute(
            start,
            split: { SwiftTestFilter.chunks($0) },
            alone: { runAlone($0, framework: Self.swiftTesting) },
            together: { chunk in
                TogetherRun(swiftTestingRun(filters: SwiftTestFilter.batches(chunk.map(SwiftTestFilter.swiftTesting))))
            }
        )
        activity = previous
        rerunProcessesLeft -= attributed.rerunProcesses
        phase.absorb(attributed)
        return phase
    }

    /// E111: after a stopped run, the candidates `reading` does not hold of test modules no process of it listed in
    /// full: a test process SwiftPM started after the watchdog fired can be killed before or while it lists its tests,
    /// so they had not started and wait in the pool, as tests missing from a stopped rerun do. A process that reached
    /// `runStarted` had listed all its tests (E5), so its modules keep their unlisted entries out (an entry the binary
    /// does not hold, such as one compiled out by `#if`, still reads NOT-RUN). A test with a namesake is held only by
    /// a result of its own file and lines (E119). Key order.
    static func unlistedAfterStop(_ candidates: [InventoryEntry], reading: RunReading) -> [PendingTest] {
        let listed = Set(reading.processes.filter(\.listedAll).flatMap(\.modules))
        let read = Set(reading.tests.map(\.key))
        let match = SwiftTestRun.matcher(reading.tests)
        let pending = candidates.map(PendingTest.init).filter { test in
            !listed.contains(test.key.module)
                && (test.hasNamesake ? match(test) == nil : !read.contains(test.key))
        }
        return pending.sorted(by: PendingTest.precedes)
    }

    /// The warning for a Swift Testing run that wrote no readable channel file (E101).
    static let noSwiftTestingResults = "no Swift Testing results: every Swift Testing test is left for EX-9's "
        + "reruns, and CR1 is not evaluated for that run"

    /// XCTest: one `--parallel` run (each test in its own process, so a trap is attributed
    /// already), then EX-9 for what the watchdog stopped or what has no xUnit result.
    mutating func runXCTest(filter: String?, candidates: [InventoryEntry]) -> ChannelPhase {
        let run = xctestRun(filters: filter.map { [$0] } ?? [])
        var phase = ChannelPhase(warnings: run.warnings)
        let pending: [PendingTest]
        if let reading = run.reading {
            (phase.tests, pending) = run.settled(reading.tests)
        } else {
            phase.warnings.append("no XCTest results: every XCTest test is rerun alone")
            pending = Self.unplaced(candidates)
        }
        let previous = activity
        activity = .rerun
        for test in pending.prefix(settings.rerunProcessLimit) {
            phase.reruns += 1
            phase.tests.append(test.result(runAlone(test, framework: Self.xctest).cell))
        }
        activity = previous
        let overflow = pending.dropFirst(settings.rerunProcessLimit)
        if !overflow.isEmpty {
            phase.warnings.append("\(overflow.count) XCTest tests left without an outcome were not rerun "
                + "(limit \(settings.rerunProcessLimit)): UNATTRIBUTED")
        }
        phase.tests += overflow.map { $0.result(CellResult(outcome: .unattributed)) }
        return phase
    }

    /// The tests XCTest can name among `candidates`: declarations that share a class and method are one to
    /// it, so one rerun is theirs together (E119).
    static func unplaced(_ candidates: [InventoryEntry]) -> [PendingTest] {
        var seen: Set<String> = []
        return candidates.map { PendingTest($0).unplaced() }.filter { seen.insert($0.id).inserted }
    }

    /// Runs `test` alone in a fresh process of its channel. The process dying with the test
    /// unresolved, or failing before the channel reported it, is a CRASH for both frameworks.
    mutating func runAlone(_ test: PendingTest, framework: String) -> AloneRun {
        let run = framework == Self.xctest
            ? xctestRun(filters: [SwiftTestFilter.xctest(test.key)])
            : swiftTestingRun(filters: [SwiftTestFilter.swiftTesting(test)])
        if run.isCompiledOut(test) {
            return .compiledOut
        }
        if run.outcome.timedOut {
            let issue = IssueEvidence(location: nil, message: Self.timedOutAlone(settings.watchdog))
            return .timedOut(CellResult(outcome: .timeout, issues: [issue], log: run.logTail))
        }
        if run.died(with: test) {
            let issue = IssueEvidence(location: nil, message: Self.crashedAlone)
            return .crashed(CellResult(outcome: .crash, issues: [issue], log: run.logTail))
        }
        return .finished(run.result(for: test)?.cell)
    }
}
