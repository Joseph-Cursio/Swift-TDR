import RevidCore

/// One `swift test` invocation's process outcome and reading.
struct SwiftTestRun {
    var outcome: ProcessOutcome
    /// `nil` when the channel's file was missing or unreadable.
    var reading: RunReading?
    /// The console, scrubbed of the package root.
    var console: String
    var warnings: [String]

    /// NO-2: the last lines of the console, bounded, for a CRASH or TIMEOUT cell.
    var logTail: String {
        CellResult.boundedLog(console)
    }

    /// The reading's result for `test` (``match(_:in:)``).
    func result(for test: PendingTest) -> TestRunResult? {
        reading.flatMap { Self.match(test, in: $0.tests) }
    }

    /// EX-9: the result in `tests` for `test`: the one with its runner ID, else the one with its
    /// key and file (ID-3), else the only one with its key.
    static func match(_ test: PendingTest, in tests: [TestRunResult]) -> TestRunResult? {
        if let exact = tests.first(where: { $0.runnerID == test.runnerID }) {
            return exact
        }
        let sameKey = tests.filter { result in
            result.key.module == test.key.module && result.key.suitePath == test.key.suitePath
                && result.key.name == test.key.name
        }
        return sameKey.first { $0.file == test.file } ?? (sameKey.count == 1 ? sameKey.first : nil)
    }
}
