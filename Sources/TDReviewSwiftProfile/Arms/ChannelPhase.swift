import TDReviewCore

/// What one channel's run of an arm produced, after EX-9's reruns.
struct ChannelPhase {
    var tests: [TestRunResult] = []
    var warnings: [String] = []
    /// Alone runs (EX-9).
    var reruns = 0
    /// E101: rerun processes of any kind (alone, half, together), against the run's budget.
    var rerunProcesses = 0
    /// E121: how many of them the overtime paid for, not the budget, and how many reruns the watchdog stopped
    /// at its expense.
    var overtime = RerunOvertime.zero
    /// CR1 (E101): the run's crashed processes whose running tests were all examined, none
    /// crashing alone; `nil` when there are none.
    var unreproducedCrash: UnreproducedCrash?

    /// Adds another channel's or batch's results.
    mutating func absorb(_ other: Self) {
        tests += other.tests
        warnings += other.warnings
        reruns += other.reruns
        rerunProcesses += other.rerunProcesses
        overtime.processes += other.overtime.processes
        overtime.stops += other.overtime.stops
        unreproducedCrash = UnreproducedCrash.merged([unreproducedCrash, other.unreproducedCrash].compactMap(\.self))
            .first
    }
}
