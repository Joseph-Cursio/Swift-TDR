import TDReviewCore

/// E121: the XCTest tests a stopped run, or one that wrote no results, left beyond the rerun limit. XCTest runs each
/// test in its own process, so rerunning them together serves every test that ends; most of them are tests SwiftPM
/// started after the watchdog fired, or never started. What is left then runs alone, within the overtime.
struct XCTestOverflow {
    /// What the reruns are taken from; what is left at the end.
    var overtime: RerunOvertime
    private(set) var phase = ChannelPhase()
    /// Tests still without an outcome.
    private(set) var pending: [PendingTest]
    /// Tests a run that ended normally had no result for: it would have none alone either.
    private var unlisted: [PendingTest] = []

    init(_ pending: [PendingTest], overtime: RerunOvertime) {
        self.pending = pending
        self.overtime = overtime
    }

    /// A hung test keeps one of SwiftPM's `width` workers, so once that many hang, the tests behind them never
    /// start. Such a group is cut in eighths, of no fewer tests than there are workers, until the tests of each can all
    /// start: a part without a hang ends soon, and one with hangs costs one stop however many it has.
    /// - Parameters:
    ///   - width: the tests SwiftPM runs at a time (its default, the active processors).
    ///   - split: cuts the tests into chunks whose filter fits one `--filter`.
    ///   - together: one `swift test --parallel` run of a chunk.
    ///   - alone: runs one test.
    mutating func rerun(
        width: Int,
        split: ([PendingTest]) -> [[PendingTest]],
        together: ([PendingTest]) -> SwiftTestRun,
        alone: (PendingTest) -> AloneRun
    ) {
        var groups = split(pending)[...]
        var left: [PendingTest] = []
        while let group = groups.popFirst() {
            guard overtime.isAvailable else {
                left += group
                continue
            }
            let run = together(group)
            let rest = absorb(group, run: run)
            if run.outcome.timedOut, run.reading != nil, rest.count > max(1, width) {
                let size = max(1, width, (rest.count + 7) / 8)
                groups += stride(from: 0, to: rest.count, by: size).map { start in
                    Array(rest[start..<min(start + size, rest.count)])
                }
            } else {
                left += rest
            }
        }
        pending = unlisted
        for test in left {
            guard overtime.isAvailable else {
                pending.append(test)
                continue
            }
            let run = alone(test)
            phase.reruns += 1
            if case .timedOut = run {
                spend(stopped: true)
            } else {
                spend(stopped: false)
            }
            phase.tests.append(test.result(run.cell))
        }
    }

    /// Keeps the outcomes `run` gave `group`; the tests to rerun. A failure the console does not explain is not kept: a
    /// namesake's output may have hidden its own (E112), and alone it has none beside it.
    private mutating func absorb(_ group: [PendingTest], run: SwiftTestRun) -> [PendingTest] {
        spend(stopped: run.outcome.timedOut)
        phase.warnings += run.warnings.map { "rerun: \($0)" }
        guard let reading = run.reading else {
            return group
        }
        let results = run.settled(reading.tests).results
        let match = SwiftTestRun.matcher(results.filter { !run.unexplained.contains($0.runnerID) })
        let listed = SwiftTestRun.matcher(reading.tests)
        var left: [PendingTest] = []
        for test in group {
            if let cell = match(test)?.cell {
                phase.tests.append(test.result(cell))
            } else if run.outcome.timedOut || listed(test) != nil {
                left.append(test)
            } else {
                unlisted.append(test)
            }
        }
        return left
    }

    private mutating func spend(stopped: Bool) {
        overtime.spend(stopped: stopped)
        phase.rerunProcesses += 1
        phase.overtime.processes += 1
        phase.overtime.stops += stopped ? 1 : 0
    }
}
