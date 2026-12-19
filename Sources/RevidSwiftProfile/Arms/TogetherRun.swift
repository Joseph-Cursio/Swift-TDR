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
    /// The test modules a process of it listed in full (E5).
    var listed: Set<String>

    init(tests: [TestRunResult]?, crashed: Bool, stopped: Bool, listed: Set<String> = []) {
        self.tests = tests
        self.crashed = crashed
        self.stopped = stopped
        self.listed = listed
    }

    /// A run of `swift test` through the stream (``SwiftArmRunner/crashed(_:)``).
    init(_ run: SwiftTestRun) {
        self.init(
            tests: run.reading?.tests, crashed: SwiftArmRunner.crashed(run), stopped: run.outcome.timedOut,
            listed: Set(run.reading?.processes.filter(\.listedAll).flatMap(\.modules) ?? [])
        )
    }

    /// Each test's result (``SwiftTestRun/matcher(_:)``), NOT-RUN for one the binary does not hold (E119);
    /// `nil` when the run read none.
    func matcher() -> ((PendingTest) -> TestRunResult?)? {
        let isCompiledOut = compiledOut()
        return tests.map(SwiftTestRun.matcher).map { match in
            { test in match(test) ?? (isCompiledOut(test) ? test.result(AloneRun.compiledOut.cell) : nil) }
        }
    }

    /// E119: whether a test this run has no result for is one its binary does not hold: the test's module was
    /// listed in full, with a namesake (an `#if`'s other branch, say) and without the test. A namesake runs in its
    /// place each time it is selected by key, so the test must not be rerun. Indexed once for many tests.
    func compiledOut() -> (PendingTest) -> Bool {
        let ran = Set((tests ?? []).map { TestSelection.bare($0.key) }.filter { listed.contains($0.module) })
        return { $0.hasNamesake && ran.contains(TestSelection.bare($0.key)) }
    }

    /// It read results, and no process crashed or was stopped: final for the tests it ran.
    var completedNormally: Bool {
        !crashed && !stopped && tests != nil
    }
}
