import TDReviewCore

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
    /// The test modules a process of it listed, in full or in part.
    var read: Set<String>
    /// E124: a target's swift-testing wrote nothing TD-Review reads, whether or not a process also died or was stopped.
    var unread: UnreadStream?

    init(
        tests: [TestRunResult]?,
        crashed: Bool,
        stopped: Bool,
        listed: Set<String> = [],
        read: Set<String> = [],
        unread: UnreadStream? = nil
    ) {
        self.tests = tests
        self.crashed = crashed
        self.stopped = stopped
        self.listed = listed
        self.read = read
        self.unread = unread
    }

    /// A run of `swift test` through the stream (``SwiftArmRunner/crashed(_:)``).
    init(_ run: SwiftTestRun) {
        self.init(
            tests: run.reading?.tests, crashed: SwiftArmRunner.crashed(run), stopped: run.outcome.timedOut,
            listed: Set(run.reading?.processes.filter(\.listedAll).flatMap(\.modules) ?? []),
            read: Set(run.reading?.processes.flatMap(\.modules) ?? []), unread: run.unread
        )
    }

    /// Each test's result (``SwiftTestRun/matcher(_:)``), NOT-RUN for one the binary does not hold (E119), INFRA for
    /// one whose target wrote nothing TD-Review reads (E124); `nil` when the run read none and does not say why.
    func matcher() -> ((PendingTest) -> TestRunResult?)? {
        guard tests != nil || unread != nil else {
            return nil
        }
        let (match, isCompiledOut) = (SwiftTestRun.matcher(tests ?? []), compiledOut())
        return { test in
            match(test) ?? (isCompiledOut(test) ? test.result(AloneRun.compiledOut.cell) : nil)
                ?? unreadCell(for: test).map(test.result)
        }
    }

    /// E124: the INFRA cell of `test`, which the run gives no result, when its target is one ``unread`` covers. A
    /// target that a readable process listed, in this run or before, is none.
    func unreadCell(for test: PendingTest) -> CellResult? {
        let module = test.key.module
        let mayBeUnread = !test.wasRead && !read.contains(module)
        guard let unread, unread.names(module) || mayBeUnread && unread.covers(module) else {
            return nil
        }
        return CellResult(outcome: .infra(raw: unread.reason))
    }

    /// E124: whether the run settles some of `chunk`. When it read nothing, the others then wait for the next run and
    /// are no suspects.
    func settlesSome(of chunk: [PendingTest]) -> Bool {
        guard let match = matcher() else {
            return false
        }
        return chunk.contains { match($0)?.cell != nil }
    }

    /// E119: whether a test this run has no result for is one its binary does not hold: the test's module was
    /// listed in full, with a namesake (an `#if`'s other branch, say) and without the test. A namesake runs in its
    /// place each time it is selected by key, so the test must not be rerun. Indexed once for many tests.
    /// E124: or no process of a run beside another swift-testing listed its module (``UnreadStream/holdsNone(of:)``).
    func compiledOut() -> (PendingTest) -> Bool {
        let ran = Set((tests ?? []).map { TestSelection.bare($0.key) }.filter { listed.contains($0.module) })
        return { test in
            test.hasNamesake && ran.contains(TestSelection.bare(test.key))
                || !read.contains(test.key.module) && unread?.holdsNone(of: test.key.module) == true
        }
    }

    /// It read results, and no process crashed or was stopped: final for the tests it ran.
    var completedNormally: Bool {
        !crashed && !stopped && tests != nil
    }
}
