import RevidCore

/// E101: what one Swift Testing run of several tests showed EX-9's attribution: its results, and
/// whether a test process crashed or the watchdog stopped it.
struct TogetherRun {
    /// The reading's results; `nil` when the run wrote no channel file or an unreadable one.
    var tests: [TestRunResult]?
    /// A crashed run: it has a reading, the watchdog did not stop it, and some process segment is
    /// incomplete (SW-19).
    var crashed: Bool
    /// The watchdog stopped it (SW-20).
    var stopped: Bool

    init(tests: [TestRunResult]?, crashed: Bool, stopped: Bool) {
        self.tests = tests
        self.crashed = crashed
        self.stopped = stopped
    }

    /// A run of `swift test` through the stream (``SwiftArmRunner/crashed(_:)``).
    init(_ run: SwiftTestRun) {
        self.init(tests: run.reading?.tests, crashed: SwiftArmRunner.crashed(run), stopped: run.outcome.timedOut)
    }

    /// It read results, and no process crashed or was stopped: final for the tests it ran.
    var completedNormally: Bool {
        !crashed && !stopped && tests != nil
    }
}
