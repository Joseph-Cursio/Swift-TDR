import RevidCore

/// EX-9's decisions for Swift Testing, free of processes (E75, E101): who gets CRASH, TIMEOUT or
/// UNATTRIBUTED after a run left tests unresolved, and which crashed processes are CR1's
/// unreproduced ones. ``SwiftArmRunner`` supplies the process runs as closures.
enum CrashAttribution {
    /// E101: EX-9's reruns from `start` (the pending tests, the run that left them, the budget of rerun
    /// processes and the halving threshold), alone, half and together runs all counting as processes.
    ///
    /// The suspects (``PendingTest/running``) are narrowed first: a crashed group of more than
    /// ``AttributionState/splitAbove``, or of more than the budget can run alone, is halved, each half
    /// one process per chunk holding fresh suspects only, when the budget holds both halves' chunks and
    /// one more. A stopped group is halved only when the budget cannot run each of its tests alone but can
    /// after halving, and no further once both parts hang (E120). Otherwise each suspect runs alone in key
    /// order (CRASH when its process dies, TIMEOUT when the watchdog stops it), keeping one process for the
    /// pool. The pool (tests that had not started, and suspects that finished alone) then runs together, in the
    /// arm's own process model, for real outcomes; a test running when that run crashes becomes a fresh suspect, so
    /// a lost start event corrects itself. A suspect that already ran alone and is running again is set aside, after
    /// the crashed run's fresh suspects have run alone without one crashing (``AttributionHold``). When
    /// the pool is empty, the suspects the budget never ran alone run together in the kept process.
    /// What has no outcome at the end is UNATTRIBUTED, with a warning. A crashed process is CR1's
    /// (``ChannelPhase/unreproducedCrash``) when none of its running tests crashed alone and every one
    /// ran alone or got a cell from a smaller group (with none running, every test it left got a cell).
    /// - Parameters:
    ///   - split: cuts a group into chunks whose filter fits one `--filter`.
    ///   - alone: runs one test in a fresh process.
    ///   - together: runs a chunk in one process.
    static func attribute(
        _ start: AttributionState,
        split: ([PendingTest]) -> [[PendingTest]],
        alone: (PendingTest) -> AloneRun,
        together: ([PendingTest]) -> TogetherRun
    ) -> ChannelPhase {
        var state = start
        while true {
            if !state.groups.isEmpty {
                let group = state.groups.removeFirst()
                state.step(group, split: split, alone: alone, together: together)
            } else {
                state.settleHolds()
                guard !state.pool.isEmpty else {
                    break
                }
                let taken = state.pool.sorted(by: PendingTest.precedes)
                state.pool = []
                state.runGroup(taken, split: split, together: together)
            }
        }
        state.runNotRerun(split: split, together: together)
        return state.finish()
    }

    /// W1 (E101): suspects of a run with a reading that never ran alone.
    static func notRerunWarning(_ count: Int, _ budget: RerunBudget) -> String {
        "\(count) tests that were running when a test process died or was stopped were not rerun alone "
            + "(\(budget.phrase)): UNATTRIBUTED"
    }

    /// W1b (E101): suspects of a run that wrote no results that never ran alone.
    static func blindNotRerunWarning(_ count: Int, _ budget: RerunBudget) -> String {
        "\(count) tests of a run that wrote no results were not rerun alone (\(budget.phrase)): UNATTRIBUTED"
    }

    /// W2 (E101): tests EX-9's reruns left without an outcome; the budget is named when earlier EX-2
    /// batches had spent some of it.
    static func leftOverWarning(_ count: Int, _ budget: RerunBudget? = nil) -> String {
        let note = budget.flatMap { $0.reduced ? " (\($0.phrase))" : nil } ?? ""
        return "\(count) tests still had no outcome after EX-9's reruns\(note): UNATTRIBUTED"
    }

    /// W4 (E120): a stopped group whose halves left no test running.
    static func stopNotReproducedWarning(_ count: Int) -> String {
        "\(count) tests were running when the watchdog stopped a test process, and none was left running when "
            + "they were rerun in two groups: what stopped it is not attributed"
    }

    /// W3 (E101): crashed processes CR1 cannot judge, because tests they left without an outcome were
    /// never examined (``AttributionState`` says when a process is examined).
    static func notEvaluatedWarning(_ processes: Int, _ budget: RerunBudget) -> String {
        "CR1 is not evaluated for \(processes) crashed test processes: some tests they left without an outcome "
            + "got none from EX-9's reruns (\(budget.phrase))"
    }
}
