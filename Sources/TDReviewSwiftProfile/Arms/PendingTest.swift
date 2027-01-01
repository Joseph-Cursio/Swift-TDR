import TDReviewCore

/// A test a run left without an outcome, waiting for EX-9's reruns (E101).
struct PendingTest {
    var key: TestKey
    var runnerID: String
    var file: String?
    /// The declaration's line, as the runner gave it or as the inventory has it (E119).
    var line: Int?
    /// The declaration's lines when the test comes from the inventory, whose key twins share (E119).
    var span: LineSpan?
    /// The inventory has a namesake of the test, so a result from another file is not this one's (E119).
    var hasNamesake = false
    /// E101: running when its process died or was stopped (SW-19); a suspect.
    var running: Bool
    /// E124: a run gave the test in the version asked for, so its target has no library that cannot write that.
    var wasRead: Bool

    init(_ result: TestRunResult) {
        key = result.key
        runnerID = result.runnerID
        file = result.file
        line = result.line
        running = result.unresolved == .startedWhenProcessDied
        // The watchdog gives a TIMEOUT without a stream.
        wasRead = result.cell?.outcome != .timeout
    }

    init(_ entry: InventoryEntry) {
        key = TestKey(module: entry.key.module, suitePath: entry.key.suitePath, name: entry.key.name)
        var runner = key
        runner.module = TestModuleNames.module(ofTarget: key.module)
        runnerID = runner.description
        file = entry.file
        line = entry.span.start
        span = entry.span
        hasNamesake = entry.key.tieBreakerFile != nil
        running = false
        wasRead = false
    }

    /// E101: identity for membership: runner ID and file, and the line for what twins share (E119).
    var id: String { [runnerID, file ?? "", span.map { String($0.start) } ?? ""].joined(separator: "\u{0}") }

    var placed: PlacedTest { PlacedTest(key: key, file: file, line: line) }

    /// E119: the test without a declaration, as XCTest's results name it: no file and no line.
    func unplaced() -> Self {
        var test = self
        (test.file, test.line, test.span) = (nil, nil, nil)
        return test
    }

    /// E119: whether `result`, of this test's key and file, can be this declaration's.
    func mayBe(_ result: TestRunResult) -> Bool {
        guard let span, let reported = result.line else {
            return true
        }
        return (span.start...span.end).contains(reported)
    }

    /// E101: the same test as a suspect, for a run that wrote no results (every test it should
    /// have run may have caused it).
    func asRunning() -> Self {
        var test = self
        test.running = true
        return test
    }

    func result(_ cell: CellResult) -> TestRunResult {
        TestRunResult(key: key, runnerID: runnerID, file: file, cell: cell, line: line)
    }

    /// NFR-1: pending tests sort by key, then file, then runner ID (as ``TestRunResult/precedes(_:_:)``).
    static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.key != rhs.key { return lhs.key < rhs.key }
        if lhs.file != rhs.file { return (lhs.file ?? "") < (rhs.file ?? "") }
        if lhs.runnerID != rhs.runnerID { return lhs.runnerID < rhs.runnerID }
        return lhs.line ?? 0 < rhs.line ?? 0
    }
}
