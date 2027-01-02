import Foundation
import TDReviewCore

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
    /// are the entries the run may report, every one a suspect when it produced no reading and no
    /// other swift-testing explains it (E124); after a stop, those of a
    /// module no process listed in full wait as not started (E111, ``unlisted(_:reading:)``).
    mutating func runSwiftTesting(filter: String?, candidates: [InventoryEntry]) -> ChannelPhase {
        settleSwiftTesting(swiftTestingRun(filters: filter.map { [$0] } ?? []), candidates: candidates)
    }

    /// Says that `step` begins, unless it is the one that goes on: the channels and batches of a run are one step, and
    /// so are the reruns after one of them.
    mutating func announce(_ step: RunStep) {
        guard step != announced else {
            return
        }
        announced = step
        onStep?(step)
    }

    /// The results of `run`, with EX-9's reruns of what it left unresolved.
    mutating func settleSwiftTesting(_ run: SwiftTestRun, candidates: [InventoryEntry]) -> ChannelPhase {
        let (settled, pending) = settled(run, candidates: candidates)
        var phase = settled
        guard !pending.isEmpty || Self.crashed(run) else {
            return phase
        }
        let previous = activity
        activity = .rerun
        let rerunning = RunStep.rerunning(arm)
        var start = AttributionState(
            pending, first: TogetherRun(run), processLimit: max(2, settings.rerunProcessLimit),
            splitAbove: settings.rerunSplitAbove, left: rerunProcessesLeft
        )
        start.overtime = overtimeLeft
        let attributed = CrashAttribution.attribute(
            start,
            split: { SwiftTestFilter.chunks($0) },
            alone: {
                announce(rerunning)
                return runAlone($0, framework: Self.swiftTesting)
            },
            together: { chunk in
                announce(rerunning)
                let filters = SwiftTestFilter.batches(chunk.map(SwiftTestFilter.swiftTesting))
                return TogetherRun(swiftTestingRun(filters: filters))
            }
        )
        activity = previous
        rerunProcessesLeft = max(
            0, rerunProcessesLeft - (attributed.rerunProcesses - attributed.overtime.processes)
        )
        spendOvertime(attributed.overtime)
        phase.absorb(attributed)
        return phase
    }

    /// What a Swift Testing run of `candidates` settled, and the tests it leaves to EX-9's reruns. When a test target
    /// has its own swift-testing (E124), its tests read INFRA and wait for nothing; the others are read as ever.
    func settled(
        _ run: SwiftTestRun, candidates: [InventoryEntry]
    ) -> (phase: ChannelPhase, pending: [PendingTest]) {
        var phase = ChannelPhase(warnings: run.warnings)
        phase.tests = run.reading?.tests.filter { $0.cell != nil } ?? []
        let unresolved = run.reading?.unresolved.map { PendingTest($0) } ?? []
        var waiting = run.reading.map { Self.unlisted(candidates, reading: $0) }
            ?? candidates.map(PendingTest.init)
        let first = TogetherRun(run)
        phase.tests += waiting.compactMap { test in first.unreadCell(for: test).map(test.result) }
        waiting.removeAll { first.unreadCell(for: $0) != nil }
        guard run.reading == nil else {
            return (phase, unresolved + (run.outcome.timedOut ? waiting : []))
        }
        guard run.unread != nil else {
            phase.warnings.append(Self.noSwiftTestingResults)
            return (phase, waiting.map { $0.asRunning() })
        }
        // What is left wrote nothing: a run that ended well held none of it. Otherwise it may have crashed, not
        // started or been compiled out, and one run of it together says which.
        guard !waiting.isEmpty, run.outcome.timedOut || !run.outcome.termination.succeeded else {
            return (phase, [])
        }
        phase.warnings.append(Self.noResults(besideUnread: waiting.count))
        return (phase, waiting)
    }

    /// The candidates `reading` does not hold of test modules no process of it listed in full. E124: a target built
    /// with a swift-testing of its own lists nothing TD-Review reads. E111: after a stopped run, a test process SwiftPM
    /// started after the watchdog fired can be killed before or while it lists its tests, so they had not started and
    /// wait in the pool, as tests missing from a stopped rerun do. A process that reached
    /// `runStarted` had listed all its tests (E5), so its modules keep their unlisted entries out (an entry the binary
    /// does not hold, such as one compiled out by `#if`, still reads NOT-RUN). A test with a namesake is held only by
    /// a result of its own file and lines (E119). Key order.
    static func unlisted(_ candidates: [InventoryEntry], reading: RunReading) -> [PendingTest] {
        let listed = Set(reading.processes.filter(\.listedAll).flatMap(\.modules))
        let read = Set(reading.tests.map(\.key))
        let match = SwiftTestRun.matcher(reading.tests)
        let pending = candidates.map(PendingTest.init).filter { test in
            !listed.contains(test.key.module)
                && (test.hasNamesake ? match(test) == nil : !read.contains(test.key))
        }
        return pending.sorted(by: PendingTest.precedes)
    }

    /// The warning for a Swift Testing run that wrote no readable channel file and may have crashed (E101).
    static let noSwiftTestingResults = "no Swift Testing results: every Swift Testing test is left for EX-9's "
        + "reruns, and CR1 is not evaluated for that run"

    /// The same for `count` tests of targets that wrote nothing, beside one whose version TD-Review does not read
    /// (E124).
    static func noResults(besideUnread count: Int) -> String {
        "no results for \(count) other Swift Testing \(count == 1 ? "test" : "tests"): left for EX-9's reruns, and CR1 "
            + "is not evaluated for that run"
    }

    /// XCTest: one `--parallel` run (each test in its own process, so a trap is attributed
    /// already), then EX-9 for what the watchdog stopped or what has no xUnit result: alone up to the limit, the
    /// rest in `--parallel` runs and what those leave alone, in overtime (E121, ``XCTestOverflow``).
    mutating func runXCTest(filter: String?, candidates: [InventoryEntry]) -> ChannelPhase {
        let run = xctestRun(filters: filter.map { [$0] } ?? [])
        var phase = ChannelPhase(warnings: run.warnings)
        let pending: [PendingTest]
        if let reading = run.reading {
            (phase.tests, pending) = run.settled(reading.tests)
        } else {
            phase.warnings.append(Self.noXCTestResults)
            pending = Self.unplaced(candidates)
        }
        let previous = activity
        activity = .rerun
        if !pending.isEmpty {
            announce(.rerunning(arm))
        }
        for test in pending.prefix(settings.rerunProcessLimit) {
            phase.reruns += 1
            phase.tests.append(test.result(runAlone(test, framework: Self.xctest).cell))
        }
        var overflow = XCTestOverflow(Array(pending.dropFirst(settings.rerunProcessLimit)), overtime: overtimeLeft)
        overflow.rerun(
            width: ProcessInfo.processInfo.activeProcessorCount,
            split: { tests in SwiftTestFilter.chunks(tests) { SwiftTestFilter.xctest($0.key) } },
            together: { chunk in
                xctestRun(filters: SwiftTestFilter.batches(chunk.map { SwiftTestFilter.xctest($0.key) }))
            },
            alone: { runAlone($0, framework: Self.xctest) }
        )
        activity = previous
        phase.absorb(overflow.phase)
        spendOvertime(overflow.phase.overtime)
        if !overflow.pending.isEmpty {
            let budget = RerunBudget(limit: settings.rerunProcessLimit, overtime: overflow.phase.overtime.processes)
            phase.warnings.append(Self.xctestNotRerunWarning(overflow.pending.count, budget))
        }
        phase.tests += overflow.pending.map { $0.result(CellResult(outcome: .unattributed)) }
        return phase
    }

    /// The warning for an XCTest run that wrote no readable xUnit file.
    static let noXCTestResults = "no XCTest results: every XCTest test is rerun"

    /// XCTest tests past the rerun limit and the overtime.
    static func xctestNotRerunWarning(_ count: Int, _ budget: RerunBudget) -> String {
        "\(count) XCTest tests left without an outcome got none from EX-9's reruns (\(budget.phrase)): UNATTRIBUTED"
    }

    /// E121: overtime is shared by the channels and batches of one ``run(selection:preassigned:)`` call.
    private mutating func spendOvertime(_ spent: RerunOvertime) {
        overtimeLeft.processes = max(0, overtimeLeft.processes - spent.processes)
        overtimeLeft.stops = max(0, overtimeLeft.stops - spent.stops)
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
        return aloneRun(run, of: test)
    }

    /// What `run`, of `test` alone, shows. A stop says something of the test itself; that the process failed says
    /// nothing when the test's target wrote nothing TD-Review reads (E124).
    func aloneRun(_ run: SwiftTestRun, of test: PendingTest) -> AloneRun {
        if run.isCompiledOut(test) {
            return .compiledOut
        }
        if run.outcome.timedOut {
            let issue = IssueEvidence(location: nil, message: Self.timedOutAlone(settings.watchdog))
            return .timedOut(CellResult(outcome: .timeout, issues: [issue], log: run.logTail))
        }
        if run.result(for: test) == nil, let cell = TogetherRun(run).unreadCell(for: test) {
            return .unread(cell)
        }
        if run.died(with: test) {
            let issue = IssueEvidence(location: nil, message: Self.crashedAlone)
            return .crashed(CellResult(outcome: .crash, issues: [issue], log: run.logTail))
        }
        return .finished(run.result(for: test)?.cell)
    }
}
