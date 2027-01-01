import TDReviewCore

/// What running one test alone in a fresh process showed (EX-9, EX-5).
enum AloneRun {
    /// The watchdog stopped the process: TIMEOUT.
    case timedOut(CellResult)
    /// The process died with the test running, or before it reported anything: CRASH.
    case crashed(CellResult)
    /// The binary holds only namesakes of the test, whatever became of them: NOT-RUN (E119).
    case compiledOut
    /// The run shows why TD-Review cannot read the test's result, whatever it was: INFRA (E124).
    case unread(CellResult)
    /// The process ended normally; the test's cell, when the channel had one.
    case finished(CellResult?)

    /// The cell this run gives the test: UNATTRIBUTED when a finished run did not report it.
    var cell: CellResult {
        switch self {
        case .timedOut(let cell), .crashed(let cell), .unread(let cell):
            cell

        case .compiledOut:
            CellResult(outcome: .notRun)

        case .finished(let cell):
            cell ?? CellResult(outcome: .unattributed)
        }
    }
}
