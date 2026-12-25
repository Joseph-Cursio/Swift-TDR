/// E101: suspects waiting to be narrowed: halved when ``halvable`` and large, else run alone.
struct AttributionGroup {
    /// Fresh suspects, sorted (``PendingTest/precedes(_:_:)``).
    var tests: [PendingTest]
    /// They were running when a process crashed or was stopped; a blind run's suspects are never halved.
    var halvable: Bool
    /// The watchdog stopped their process: halved only when the budget cannot run each alone, since a part
    /// that hangs costs the watchdog's time again (E120, ``AttributionState/shouldHalve(_:)``).
    var stopped: Bool

    /// The fresh suspects of `run`, sorted.
    init(_ suspects: [PendingTest], of run: TogetherRun) {
        tests = suspects
        stopped = run.stopped && run.tests != nil
        halvable = run.crashed || stopped
    }
}
