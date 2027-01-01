import TDReviewCore

extension AttributionState {
    /// With no group queued and the pool empty: the suspects the budget never ran alone run together,
    /// in key order, one process per chunk while any is left (the process kept for the pool, which
    /// needs none). A cell is final; every other test stays not rerun alone, and a crash of that run
    /// is one more crashed process.
    mutating func runNotRerun(split: ([PendingTest]) -> [[PendingTest]], together: ([PendingTest]) -> TogetherRun) {
        let tests = outOfBudget.sorted(by: PendingTest.precedes)
        guard !tests.isEmpty else {
            return
        }
        outOfBudget = []
        for chunk in split(tests) {
            guard left > 0 else {
                outOfBudget += chunk
                continue
            }
            left -= 1
            phase.rerunProcesses += 1
            let run = together(chunk)
            recordHang(of: run, suspects: [])
            let match = run.matcher()
            var running: [PendingTest] = []
            var rest: [PendingTest] = []
            for test in chunk {
                let result = match?(test)
                if let cell = result?.cell {
                    phase.tests.append(test.result(cell))
                    cleared.insert(test.id)
                    resolved.insert(test.id)
                    continue
                }
                outOfBudget.append(test)
                if run.tests == nil || result?.unresolved == .startedWhenProcessDied {
                    running.append(test)
                } else {
                    rest.append(test)
                }
            }
            if run.crashed {
                crashes.append(CrashedProcess(running: running, waiting: rest))
            }
        }
    }
}
