import RevidCore

/// One `swift test` invocation's process outcome and reading.
struct SwiftTestRun {
    var outcome: ProcessOutcome
    /// `nil` when the channel's file was missing or unreadable.
    var reading: RunReading?
    /// The console, scrubbed of the package root.
    var console: String
    var warnings: [String]
    /// XCTest failures the console says nothing about, by runner ID.
    var unexplained: Set<String> = []

    /// E111: the results that stand, and the tests whose process the watchdog may have stopped, to be rerun
    /// alone. First those that ended without a result, so that the test that hung is within the rerun limit;
    /// then those that failed with nothing on the console: killed before they printed anything, or their
    /// output could not be told from a namesake's (E112).
    func settled(_ tests: [TestRunResult]) -> (results: [TestRunResult], stopped: [PendingTest]) {
        guard outcome.timedOut else { return (tests, []) }
        var results: [TestRunResult] = []
        var ended: [PendingTest] = []
        var silent: [PendingTest] = []
        for test in tests {
            if test.cell?.outcome == .crash,
               test.cell?.issues.first?.message == XCTestResultReader.endedWithoutResult {
                ended.append(PendingTest(test))
            } else if unexplained.contains(test.runnerID) {
                silent.append(PendingTest(test))
            } else {
                results.append(test)
            }
        }
        return (results, ended + silent)
    }

    /// NO-2: the last lines of the console, bounded, for a CRASH or TIMEOUT cell; a crash's backtrace
    /// is cut to the crashed thread first (E112).
    var logTail: String {
        CellResult.boundedLog(SwiftBacktraceTrimmer.trim(console))
    }

    /// The reading's result for `test` (``match(_:in:)``).
    func result(for test: PendingTest) -> TestRunResult? {
        reading.flatMap { Self.match(test, in: $0.tests) }
    }

    /// E101: ``match(_:in:)`` with its lookups indexed once, for many tests against one reading
    /// (`first(where:)` per test would be quadratic on a pool of thousands).
    static func matcher(_ tests: [TestRunResult]) -> (PendingTest) -> TestRunResult? {
        var byRunnerID: [String: TestRunResult] = [:]
        var byKey: [String: [TestRunResult]] = [:]
        for result in tests {
            if byRunnerID[result.runnerID] == nil {
                byRunnerID[result.runnerID] = result
            }
            byKey[keyIndex(result.key), default: []].append(result)
        }
        return { test in
            if let exact = byRunnerID[test.runnerID] {
                return exact
            }
            let sameKey = byKey[keyIndex(test.key)] ?? []
            return sameKey.first { $0.file == test.file } ?? (sameKey.count == 1 ? sameKey.first : nil)
        }
    }

    /// Module, suite path and name: what ``match(_:in:)`` compares.
    private static func keyIndex(_ key: TestKey) -> String {
        ([key.module] + key.suitePath + [key.name]).joined(separator: "\u{0}")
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
