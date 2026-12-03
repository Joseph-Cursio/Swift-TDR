import RevidCore

/// A test a run left without an outcome, waiting for EX-9's reruns (E101).
struct PendingTest {
    var key: TestKey
    var runnerID: String
    var file: String?
    /// E101: running when its process died or was stopped (SW-19); a suspect.
    var running: Bool

    init(_ result: TestRunResult) {
        key = result.key
        runnerID = result.runnerID
        file = result.file
        running = result.unresolved == .startedWhenProcessDied
    }

    init(_ entry: InventoryEntry) {
        key = TestKey(module: entry.key.module, suitePath: entry.key.suitePath, name: entry.key.name)
        runnerID = key.description
        file = entry.file
        running = false
    }

    /// E101: identity for membership: runner ID and file.
    var id: String { runnerID + "\u{0}" + (file ?? "") }

    /// E101: the same test as a suspect, for a run that wrote no results (every test it should
    /// have run may have caused it).
    func asRunning() -> Self {
        var test = self
        test.running = true
        return test
    }

    func result(_ cell: CellResult) -> TestRunResult {
        TestRunResult(key: key, runnerID: runnerID, file: file, cell: cell)
    }

    /// NFR-1: pending tests sort by key, then file, then runner ID (as ``TestRunResult/precedes(_:_:)``).
    static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.key != rhs.key { return lhs.key < rhs.key }
        if lhs.file != rhs.file { return (lhs.file ?? "") < (rhs.file ?? "") }
        return lhs.runnerID < rhs.runnerID
    }
}
