extension AttributionState {
    /// E101, E120: a crashed group is halved while it is above `splitAbove` or larger than the budget can run
    /// alone; a hung one (stopped, or of a run that wrote no results, E121) only in the second case, and only when
    /// halving can end with a part it can. In overtime both halves may hang and leave a stop for the tests alone.
    func shouldHalve(_ group: AttributionGroup) -> Bool {
        let count = group.tests.count
        guard group.halvable, count > 1, left >= 3 else {
            return false
        }
        if group.hung {
            return count > left - 1 && canNarrow(count) && (!overtimeOpen || overtimeStopsLeft > 2)
        }
        return count > splitAbove || count > left - 1
    }

    /// E120: whether halving a group of `count`, two processes a level, reaches a part whose tests the budget
    /// can still run alone. Otherwise it would spend the processes that could have run the hang alone, and only
    /// an alone run gives TIMEOUT.
    private func canNarrow(_ count: Int) -> Bool {
        var (part, budget) = (count, left)
        while part > budget - 1 {
            guard budget >= 3 else {
                return false
            }
            budget -= 2
            part = (part + 1) / 2
        }
        return true
    }

    /// E120: after a hung `group` was halved at `cut`, the groups its halves queued from `queued` on. When more
    /// than one part hung, halving narrows nothing at the watchdog's price: their tests run alone. When none did,
    /// no smaller group shows the hang: ``searchJointHangs(split:together:)`` looks for tests that hang only
    /// together, once every test has its outcome (E121). It cannot see tests end whose results are unreadable (E124).
    mutating func settleHalves(of group: AttributionGroup, cut: Int, from queued: Int) {
        let hung = groups.indices.suffix(from: queued).filter { groups[$0].hung }
        if hung.count > 1 {
            for index in hung {
                groups[index].halvable = false
            }
        } else if groups.count == queued {
            if group.blind, !group.stopped {
                phase.warnings.append(CrashAttribution.blindNotReproducedWarning(group.tests.count))
            } else if group.tests.allSatisfy({ resolved.contains($0.id) }),
                      !group.tests.allSatisfy({ unreadable.contains($0.id) }) {
                jointHangs.append(JointHang(tests: group.tests, cut: cut, blind: group.blind, ended: group.ended))
            } else {
                phase.warnings.append(CrashAttribution.stopNotReproducedWarning(group.tests.count, blind: group.blind))
            }
        }
    }

    // MARK: - Overtime (E121)

    /// Whether a group or the pool is to be run. When neither is, held tests may return to the pool, overtime may
    /// open, and the suspects never run alone run together in the process kept for them, which may itself hang.
    mutating func hasWork(
        split: ([PendingTest]) -> [[PendingTest]],
        together: ([PendingTest]) -> TogetherRun
    ) -> Bool {
        if !groups.isEmpty {
            return true
        }
        settleHolds()
        if !pool.isEmpty || openOvertime(split: split, together: together) {
            return true
        }
        runNotRerun(split: split, together: together)
        return openOvertime(split: split, together: together)
    }

    /// Stops overtime still allows.
    var overtimeStopsLeft: Int { overtime.stops - overtimeStops }

    /// E121: with the budget spent after a hang, and suspects never run alone or tests no together run had a
    /// process for, adds the overtime processes, once. The tests without a process go back to the pool. The suspects
    /// run together: the hangs found so far are not among them, so one process may settle them all; what still hangs is
    /// narrowed as usual. `false` when there is nothing to open it for.
    mutating func openOvertime(
        split: ([PendingTest]) -> [[PendingTest]],
        together: ([PendingTest]) -> TogetherRun
    ) -> Bool {
        guard sawHang, !overtimeOpen, overtime.isAvailable, !(outOfBudget.isEmpty && notRun.isEmpty) else {
            return false
        }
        startOvertime()
        pool += notRun
        notRun = []
        let tests = outOfBudget.sorted(by: PendingTest.precedes)
        outOfBudget = []
        runGroup(tests, split: split, together: together)
        return true
    }

    /// E121: a later EX-2 batch may begin with no process to run a test alone and then the pool: after a first run
    /// that was stopped or wrote no results, overtime starts at once.
    mutating func openOvertimeWithoutBudget() {
        if left < 2, sawHang, overtime.isAvailable {
            startOvertime()
        }
    }

    private mutating func startOvertime() {
        overtimeOpen = true
        left += overtime.processes
    }

    /// Notes a stopped run, or one that wrote no results, and its fresh suspects, and counts a stop.
    mutating func recordHang(of run: TogetherRun, suspects: [PendingTest]) {
        if run.tests == nil {
            blind.formUnion(suspects.map(\.id))
        }
        if run.stopped || run.tests == nil {
            sawHang = true
        }
        if run.stopped {
            recordStop()
        }
    }

    /// E121: the watchdog stopped a rerun. In overtime, the last stop allowed leaves only the process kept for a
    /// together run, which gives the tests that finished alone their outcomes.
    mutating func recordStop() {
        guard overtimeOpen else {
            return
        }
        overtimeStops += 1
        if overtimeStopsLeft <= 0 {
            left = min(left, 1)
        }
    }

    /// What was taken from the overtime: the processes beyond the budget this attribution began with, and the
    /// search's.
    var overtimeSpent: RerunOvertime {
        RerunOvertime(
            processes: max(0, phase.rerunProcesses - searchProcesses - leftAtStart) + searchProcesses,
            stops: overtimeStops
        )
    }
}
