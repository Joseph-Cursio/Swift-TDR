import RevidCore

/// A test a run left without an outcome, waiting for an isolated rerun (EX-9).
struct PendingTest {
    var key: TestKey
    var runnerID: String
    var file: String?

    init(_ result: TestRunResult) {
        key = result.key
        runnerID = result.runnerID
        file = result.file
    }

    init(_ entry: InventoryEntry) {
        key = TestKey(module: entry.key.module, suitePath: entry.key.suitePath, name: entry.key.name)
        runnerID = key.description
        file = entry.file
    }

    func result(_ cell: CellResult) -> TestRunResult {
        TestRunResult(key: key, runnerID: runnerID, file: file, cell: cell)
    }
}
