import TDReviewCore

/// E101: suspects waiting to be narrowed: halved when ``halvable`` and large, else run alone.
struct AttributionGroup {
    /// Fresh suspects, sorted (``PendingTest/precedes(_:_:)``).
    var tests: [PendingTest]
    /// Halving may narrow them: they were left by a process that crashed or was stopped, or by a run that wrote no
    /// results (E121), and not by two parts that both hung (E120).
    var halvable: Bool
    /// The watchdog stopped their process, or their run wrote no results: halved only when the budget cannot run
    /// each alone, since a part that hangs costs the watchdog's time again (E120, E121,
    /// ``AttributionState/shouldHalve(_:)``).
    var hung: Bool
    /// Their run wrote no results.
    var blind: Bool
    /// The watchdog stopped their process.
    var stopped: Bool
    /// The tests of the same test modules that had ended when their process was stopped: what one of them left
    /// behind may be what stopped the others (E121).
    var ended: [PendingTest] = []

    /// The fresh suspects of `run`, sorted.
    init(_ suspects: [PendingTest], of run: TogetherRun) {
        tests = suspects
        blind = run.tests == nil
        stopped = run.stopped
        hung = stopped || blind
        halvable = run.crashed || hung
        if run.stopped, let results = run.tests {
            let modules = Set(suspects.map(\.key.module))
            ended = results.filter { $0.cell != nil && modules.contains($0.key.module) }.map { PendingTest($0) }
            ended.sort(by: PendingTest.precedes)
        }
    }
}
