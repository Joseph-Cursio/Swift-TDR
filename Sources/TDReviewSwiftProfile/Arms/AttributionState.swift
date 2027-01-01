import TDReviewCore

/// E101: EX-9's attribution in progress, for ``CrashAttribution/attribute(_:split:alone:together:)``.
///
/// A *suspect* is a pending test that was running when its process died or was stopped (or every
/// test of a run that wrote no results); it is *fresh* until it has run alone, and each test runs
/// alone at most once. The *pool* holds pending tests that are not suspects: they had not started,
/// so they cannot have caused the crash; a suspect that finished alone goes back to it (E17 takes
/// its outcome from a together run). A suspect that already ran alone and is running again in a
/// crashed run beside fresh suspects is held (``AttributionHold``) until they have run alone. Sets
/// hold ``PendingTest/id``s for membership only; queues are FIFO and every list is sorted, so the
/// same readings give the same calls and results (NFR-1).
struct AttributionState {
    /// Rerun processes left in the run's budget.
    var left: Int
    /// The configured limit (``ArmSettings/rerunProcessLimit``), for the warnings.
    let limit: Int
    /// What was left of the budget when this attribution began; below ``limit`` for a later EX-2
    /// batch of a run whose earlier batches spent some, and then named in the warnings.
    let leftAtStart: Int
    /// A crashed group of more suspects is halved (``ArmSettings/rerunSplitAbove``).
    let splitAbove: Int
    var ranAlone: Set<String> = []
    var crashedAlone: Set<String> = []
    /// Tests that ran alone or got a cell from a together run.
    var cleared: Set<String> = []
    /// Tests that got a final cell: CRASH or TIMEOUT alone, or a cell from a together run (a test that
    /// finished alone has none, E17).
    var resolved: Set<String> = []
    /// Suspects only because a run wrote no results.
    var blind: Set<String> = []
    /// Each crashed process, in the order the processes ran.
    var crashes: [CrashedProcess] = []
    var groups: [AttributionGroup] = []
    var pool: [PendingTest] = []
    /// Tests that ran alone, waiting on a crashed run's fresh suspects, in the order the runs crashed.
    var holds: [AttributionHold] = []
    /// Suspects never run alone: the budget had one process left, kept for a together run; they run
    /// together in it when the pool is empty (``runNotRerun(split:together:)``).
    var outOfBudget: [PendingTest] = []
    /// Chunks of a together run that got no process.
    var notRun: [PendingTest] = []
    /// A run, alone or together, was stopped, or one wrote no results: overtime may open (E121).
    var sawHang = false
    /// E121: what may run beyond ``left`` once it is spent (``openOvertime(split:together:)``).
    var overtime = RerunOvertime.zero
    var overtimeOpen = false
    /// The reruns the watchdog stopped in overtime and in the search for joint hangs.
    var overtimeStops = 0
    /// The processes of that search, which the overtime pays for.
    var searchProcesses = 0
    /// The tests that search may still rerun in processes that end.
    var searchWork = 0
    /// Stopped groups no half of which hung (``searchJointHangs(split:together:)``).
    var jointHangs: [JointHang] = []
    /// Tests that still have no outcome: set aside, missing from a finished run, or out of budget.
    var leftOver: [PendingTest] = []
    var phase = ChannelPhase()
    /// Tests that read INFRA because a run showed that their results cannot be read (E124).
    var unreadable: Set<String> = []

    /// The start: `first`'s running tests are the suspects (halvable when it crashed or was stopped), the rest
    /// the pool; at most `left` rerun processes (default `processLimit`, the configured limit).
    init(_ pending: [PendingTest], first: TogetherRun, processLimit: Int, splitAbove: Int, left: Int? = nil) {
        self.left = max(0, left ?? processLimit)
        limit = processLimit
        leftAtStart = self.left
        self.splitAbove = splitAbove
        let sorted = pending.sorted(by: PendingTest.precedes)
        let suspects = sorted.filter(\.running)
        if first.crashed {
            crashes.append(CrashedProcess(running: suspects, waiting: sorted.filter { !$0.running }))
        }
        if !suspects.isEmpty {
            groups.append(AttributionGroup(suspects, of: first))
        }
        pool = sorted.filter { !$0.running }
        recordHang(of: first, suspects: suspects)
    }

    /// One queued group: halved when ``shouldHalve(_:)`` says so and the budget holds both halves' chunks
    /// plus the process kept for the pool, else each test alone.
    mutating func step(
        _ group: AttributionGroup,
        split: ([PendingTest]) -> [[PendingTest]],
        alone: (PendingTest) -> AloneRun,
        together: ([PendingTest]) -> TogetherRun
    ) {
        let count = group.tests.count
        if shouldHalve(group) {
            let cut = (count + 1) / 2
            let halves = [Array(group.tests[..<cut]), Array(group.tests[cut...])].map(split)
            if halves.joined().count < left {
                let queued = groups.count
                for chunks in halves {
                    runChunks(chunks, together: together)
                }
                if group.hung {
                    settleHalves(of: group, cut: cut, from: queued)
                }
                return
            }
        }
        for test in group.tests {
            runAlone(test, alone: alone)
        }
    }

    /// EX-9: `test` alone, CRASH or TIMEOUT final; one that finishes goes back to the pool (E17).
    /// One process is always kept for the together run.
    mutating func runAlone(_ test: PendingTest, alone: (PendingTest) -> AloneRun) {
        guard left > 1 else {
            outOfBudget.append(test)
            return
        }
        left -= 1
        phase.reruns += 1
        phase.rerunProcesses += 1
        ranAlone.insert(test.id)
        cleared.insert(test.id)
        switch alone(test) {
        case .crashed(let cell):
            phase.tests.append(test.result(cell))
            resolved.insert(test.id)
            crashedAlone.insert(test.id)

        case .timedOut(let cell):
            phase.tests.append(test.result(cell))
            resolved.insert(test.id)
            sawHang = true
            recordStop()

        case .unread(let cell):
            phase.tests.append(test.result(cell))
            resolved.insert(test.id)

        case .compiledOut:
            phase.tests.append(test.result(AloneRun.compiledOut.cell))
            resolved.insert(test.id)

        case .finished:
            pool.append(test)
        }
    }

    /// A half or the pool, one process per chunk `split` gives: a cell is final; a running test is a
    /// new suspect, or, when it already ran alone, held while a crashed run has fresh suspects and set
    /// aside otherwise; the rest return to the pool when the run made progress, as one does that read nothing and
    /// says why for some tests (E124).
    mutating func runGroup(
        _ tests: [PendingTest],
        split: ([PendingTest]) -> [[PendingTest]],
        together: ([PendingTest]) -> TogetherRun
    ) {
        runChunks(split(tests), together: together)
    }

    /// ``runGroup(_:split:together:)`` for chunks already cut; a chunk with no process left waits for the overtime.
    /// When tests that finished alone write no results together, one of them keeps the others' from being
    /// written (E121, ``rerunMuted(_:together:)``).
    private mutating func runChunks(_ chunks: [[PendingTest]], together: ([PendingTest]) -> TogetherRun) {
        for chunk in chunks {
            guard left > 0 else {
                notRun += chunk
                continue
            }
            left -= 1
            phase.rerunProcesses += 1
            let run = together(chunk)
            let absorbed = run.tests == nil && !run.stopped ? rerunMuted(chunk, together: together) : chunk
            if !absorbed.isEmpty {
                absorb(absorbed, run: run)
            }
        }
    }

    /// A chunk that wrote no results without being stopped: the tests of it left to absorb. When all finished alone,
    /// they are halved, a process that ends being cheap; without processes for it they wait for the overtime. Beside
    /// tests that have not run alone, which become suspects, they go back to the pool.
    private mutating func rerunMuted(
        _ chunk: [PendingTest], together: ([PendingTest]) -> TogetherRun
    ) -> [PendingTest] {
        let finished = chunk.filter { ranAlone.contains($0.id) }
        guard finished.count == chunk.count else {
            pool += finished
            return chunk.filter { !ranAlone.contains($0.id) }
        }
        if chunk.count > 1, left > 1 {
            let cut = (chunk.count + 1) / 2
            runChunks([Array(chunk[..<cut]), Array(chunk[cut...])], together: together)
            return []
        }
        if chunk.count > 1, !overtimeOpen, overtime.isAvailable {
            sawHang = true
            notRun += chunk
            return []
        }
        return chunk
    }

    /// Sorts one chunk's tests by what its together run showed.
    private mutating func absorb(_ chunk: [PendingTest], run: TogetherRun) {
        let match = run.matcher()
        let isBlind = run.tests == nil && !run.settlesSome(of: chunk)
        var running: [PendingTest] = []
        var suspects: [PendingTest] = []
        var again: [PendingTest] = []
        var rest: [PendingTest] = []
        var progress = false
        for var test in chunk {
            let result = match?(test)
            test.wasRead = test.wasRead || run.read.contains(test.key.module)
            if let cell = result?.cell {
                phase.tests.append(test.result(cell))
                cleared.insert(test.id)
                resolved.insert(test.id)
                if run.unreadCell(for: test) != nil { unreadable.insert(test.id) }
                progress = true
            } else if isBlind || result?.unresolved == .startedWhenProcessDied {
                running.append(test)
                progress = true
                if ranAlone.contains(test.id) {
                    again.append(test)
                } else {
                    suspects.append(test)
                }
            } else if run.completedNormally {
                leftOver.append(test)
            } else {
                rest.append(test)
            }
        }
        if run.crashed {
            crashes.append(CrashedProcess(running: running, waiting: rest))
        }
        recordHang(of: run, suspects: suspects)
        if !suspects.isEmpty {
            groups.append(AttributionGroup(suspects.sorted(by: PendingTest.precedes), of: run))
        }
        // A crash that fresh suspects may explain does not yet set aside the tests that ran alone (#22);
        // a stopped run, or one with no fresh suspect, does (#18).
        if run.crashed, !suspects.isEmpty, !again.isEmpty {
            holds.append(AttributionHold(tests: again, suspects: Set(suspects.map(\.id))))
        } else {
            leftOver += again
        }
        if progress {
            pool += rest
        } else {
            leftOver += rest
        }
    }

    /// With no group queued: a hold whose fresh suspects include one that crashed alone returns its
    /// tests to the pool (the crash is explained); one with a fresh suspect still in the pool waits for
    /// the pool run; one with a fresh suspect the budget never ran alone returns its tests to the pool
    /// (that suspect is not in the pool run, so it cannot crash it); the rest, whose fresh suspects all
    /// ran alone or got a cell, none crashing alone, are set aside.
    mutating func settleHolds() {
        let waiting = Set(pool.map(\.id).filter { !ranAlone.contains($0) })
        let notRerun = Set(outOfBudget.map(\.id))
        var kept: [AttributionHold] = []
        for hold in holds {
            if !hold.suspects.isDisjoint(with: crashedAlone) {
                pool += hold.tests
            } else if !hold.suspects.isDisjoint(with: waiting) {
                kept.append(hold)
            } else if !hold.suspects.isDisjoint(with: notRerun) {
                pool += hold.tests
            } else {
                leftOver += hold.tests
            }
        }
        holds = kept
    }

    /// A crashed process is examined when every running test ran alone or got a cell from a smaller
    /// group; one with no running test, when every test it left without an outcome got a cell later
    /// (a test that finished alone and then had no outcome does not count).
    private func examined(_ process: CrashedProcess) -> Bool {
        if process.running.isEmpty {
            return process.waiting.allSatisfy { resolved.contains($0.id) }
        }
        return process.running.allSatisfy { cleared.contains($0.id) }
    }

    /// The end: UNATTRIBUTED for what has no outcome, the warnings, and CR1's record.
    mutating func finish() -> ChannelPhase {
        leftOver += holds.flatMap(\.tests) + notRun
        holds = []
        let unattributed = CellResult(outcome: .unattributed)
        phase.tests += (outOfBudget + leftOver).map { $0.result(unattributed) }
        let seen = outOfBudget.filter { !blind.contains($0.id) }.count
        let blindOnly = outOfBudget.count - seen
        phase.overtime = overtimeSpent
        let budget = RerunBudget(limit: limit, leftAtStart: leftAtStart, overtime: phase.overtime.processes)
        if seen > 0 {
            phase.warnings.append(CrashAttribution.notRerunWarning(seen, budget))
        }
        if blindOnly > 0 {
            phase.warnings.append(CrashAttribution.blindNotRerunWarning(blindOnly, budget))
        }
        if !leftOver.isEmpty {
            phase.warnings.append(CrashAttribution.leftOverWarning(leftOver.count, budget))
        }
        var recorded: [[PendingTest]] = []
        var unexamined = 0
        for process in crashes where !process.running.contains(where: { crashedAlone.contains($0.id) }) {
            if examined(process) {
                recorded.append(process.running)
            } else {
                unexamined += 1
            }
        }
        if unexamined > 0 {
            phase.warnings.append(CrashAttribution.notEvaluatedWarning(unexamined, budget))
        }
        if !recorded.isEmpty {
            let suspects = recorded.flatMap(\.self)
            phase.unreproducedCrash = UnreproducedCrash(
                processes: recorded.count, suspects: suspects.map(\.placed),
                rerunAlone: suspects.filter { ranAlone.contains($0.id) }.map(\.placed)
            )
        }
        phase.tests.sort(by: TestRunResult.precedes)
        return phase
    }
}
