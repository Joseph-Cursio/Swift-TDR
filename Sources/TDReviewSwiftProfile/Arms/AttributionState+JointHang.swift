import TDReviewCore

/// E121: which tests hang only when they run in one process.
extension AttributionState {
    /// What a diagnostic rerun of some of a ``JointHang``'s tests showed.
    private enum Probe {
        /// The watchdog stopped it.
        case hung
        /// Every process of it ended normally.
        case finished
        /// It crashed or wrote no results, or the overtime or the work allowed was spent.
        case unknown
    }

    /// The search may rerun this many times a group's tests in processes that end: such a process takes the time
    /// its tests take, which for tests that share the main actor is the sum of theirs. A pair among 1,000 needs
    /// about 25 times at worst, 10 on average.
    private static let workFactor = 30

    /// After every test has its outcome: each group no half of which hung is rerun together with the tests that had
    /// ended beside it. If they hang again, tests that are enough to hang are looked for, and those of the group that
    /// passed read UNATTRIBUTED (EX-9: a hang no test shows alone); a test that had ended before the stop keeps the
    /// outcome it had there. A warning says what was found. When the search does not end with such tests, every
    /// outcome stands. The overtime pays for its processes and stops, those of all groups together, so the budget
    /// a later batch shares is untouched; without overtime left, or when the group needs more than one `--filter`,
    /// only the warning is given.
    mutating func searchJointHangs(
        split: ([PendingTest]) -> [[PendingTest]],
        together: ([PendingTest]) -> TogetherRun
    ) {
        for hang in jointHangs {
            let count = hang.tests.count
            let candidates = hang.candidates
            searchWork = Self.workFactor * candidates.count
            switch split(candidates).count == 1 ? probe(candidates, together: together) : .unknown {
            case .unknown:
                phase.warnings.append(CrashAttribution.stopNotReproducedWarning(count, blind: hang.blind))

            case .finished:
                phase.warnings.append(CrashAttribution.stopNotRepeatedWarning(count, blind: hang.blind))

            case .hung:
                if let found = narrow(hang, together: together) {
                    withdrawPasses(of: found, in: hang.tests)
                    phase.warnings.append(
                        CrashAttribution.jointHangWarning(count, found.map(\.key), blind: hang.blind)
                    )
                } else {
                    phase.warnings.append(CrashAttribution.jointHangNotNarrowedWarning(count, blind: hang.blind))
                }
            }
        }
        jointHangs = []
    }

    /// Candidates of `hang`, which hung as a whole, that were seen to hang by themselves; `nil` when the reruns do not
    /// end with such a set. `fixed` and the first `high` tests hang together; `fixed` and the first `low` do not.
    /// The last test of the shortest prefix that hangs with `fixed` belongs to the set, so it joins `fixed`.
    ///
    /// A prefix grows by an eighth of what is left, from the side that ends: each round costs one stop at most, and a
    /// stop costs the watchdog's time. A pair among up to 1,000 running tests takes at most 8 stops here, after
    /// the group's own.
    private mutating func narrow(_ hang: JointHang, together: ([PendingTest]) -> TogetherRun) -> [PendingTest]? {
        var fixed: [PendingTest] = []
        let tests = hang.candidates
        var (low, high) = (hang.quiet, tests.count)
        while high > 0 {
            while high - low > 1 {
                let step = (high - low + 7) / 8
                var end = low + step
                while end < high {
                    switch probe(fixed + tests[..<end], together: together) {
                    case .unknown:
                        return nil

                    case .finished:
                        low = end
                        end += step

                    case .hung:
                        high = end
                    }
                }
            }
            high -= 1
            fixed.append(tests[high])
            low = 0
            // One test alone had an outcome beside others.
            if fixed.count > 1 {
                switch probe(fixed, together: together) {
                case .unknown:
                    return nil

                case .finished:
                    break

                case .hung:
                    return fixed.sorted(by: PendingTest.precedes)
                }
            }
        }
        return nil
    }

    /// Reruns `tests` together for what it shows only: their cells stand. A crash of it is CR1's to judge.
    private mutating func probe(_ tests: [PendingTest], together: ([PendingTest]) -> TogetherRun) -> Probe {
        guard overtimeSpent.processes < overtime.processes, overtimeStopsLeft > 0,
              searchWork >= tests.count else {
            return .unknown
        }
        phase.rerunProcesses += 1
        searchProcesses += 1
        let sorted = tests.sorted(by: PendingTest.precedes)
        let run = together(sorted)
        if run.stopped {
            overtimeStops += 1
            return .hung
        }
        searchWork -= tests.count
        if run.crashed {
            let match = run.matcher()
            let running = sorted.filter { match?($0)?.unresolved == .startedWhenProcessDied }
            crashes.append(CrashedProcess(running: running, waiting: []))
        }
        return run.completedNormally ? .finished : .unknown
    }

    /// A pass beside other tests does not say what the test does beside the ones it hangs with; a failure stands.
    private mutating func withdrawPasses(of tests: [PendingTest], in group: [PendingTest]) {
        let found = Set(tests.map(\.placed)).intersection(group.map(\.placed))
        for index in phase.tests.indices where phase.tests[index].outcome == .pass {
            let test = PendingTest(phase.tests[index])
            if found.contains(test.placed) {
                phase.tests[index] = test.result(CellResult(outcome: .unattributed))
            }
        }
    }
}
