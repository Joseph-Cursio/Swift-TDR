import RevidCore

/// EX-9's decisions for Swift Testing, free of processes: who gets CRASH, TIMEOUT or
/// UNATTRIBUTED after a run left tests unresolved, and when a crash is CR1's unreproduced one.
/// ``SwiftArmRunner`` supplies the process runs as closures.
enum CrashAttribution {
    /// EX-9: each pending test alone (CRASH when its process dies, TIMEOUT when the watchdog
    /// stops it); the others then run together once more, in the arm's own process model, for
    /// a real outcome; what still has none is UNATTRIBUTED. Tests past `limit` are not rerun:
    /// UNATTRIBUTED, with a warning.
    /// - Parameters:
    ///   - alone: runs one test in a fresh process.
    ///   - together: runs the survivors in one process and returns the results it read.
    static func isolate(
        _ pending: [PendingTest],
        limit: Int,
        alone: (PendingTest) -> AloneRun,
        together: ([PendingTest]) -> [TestRunResult]
    ) -> ChannelPhase {
        var phase = ChannelPhase()
        let limited = Array(pending.prefix(limit))
        let overflow = pending.dropFirst(limit)
        if !overflow.isEmpty {
            phase.warnings.append("\(overflow.count) tests left without an outcome were not rerun "
                + "(limit \(limit)): UNATTRIBUTED")
        }
        phase.tests += overflow.map { $0.result(CellResult(outcome: .unattributed)) }

        var survivors: [PendingTest] = []
        for test in limited {
            phase.reruns += 1
            switch alone(test) {
            case .timedOut(let cell), .crashed(let cell):
                phase.tests.append(test.result(cell))

            case .finished:
                survivors.append(test)
            }
        }
        guard !survivors.isEmpty else {
            return phase
        }
        let results = together(survivors)
        for test in survivors {
            let cell = SwiftTestRun.match(test, in: results)?.cell ?? CellResult(outcome: .unattributed)
            phase.tests.append(test.result(cell))
        }
        return phase
    }

    /// EX-9, CR1: a test process died and no isolated rerun reproduced a CRASH, so the crash
    /// came only from tests running together.
    static func unreproducedCrash(crashedProcess: Bool, isolated: [TestRunResult]) -> Bool {
        crashedProcess && !isolated.contains { $0.outcome == .crash }
    }
}
