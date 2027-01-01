/// One test process's records within a stream file (SW-19, E5). SwiftPM runs each test
/// bundle in its own process and appends each process's stream to the file in turn: a
/// segment is that process's test records, `runStarted`, events and, if it lived, `runEnded`.
struct StreamSegment: Sendable {
    var runStarted = false
    /// E111: the wall-clock time of the segment's `runStarted`, seconds since 1970.
    var startedAt: Double?
    var runEnded = false
    /// Function observations by runner ID.
    var tests: [String: TestObservation] = [:]
    /// Suite records by runner ID: their declared location.
    var suites: [String: StreamSourceLocation?] = [:]
    /// Suites the stream skipped, with the skip's messages.
    var skippedSuites: [String: [StreamMessage]] = [:]
    var cancelledSuites: Set<String> = []
    var suiteIssues: [String: [RecordedIssue]] = [:]

    /// A runner ID names a function (its last component is `File.swift:line:col`) rather
    /// than a suite.
    static func isFunctionID(_ runnerID: String) -> Bool {
        guard let last = runnerID.split(separator: "/").last else {
            return false
        }
        return RunnerTestID.isSourceLocation(String(last))
    }

    mutating func declare(function id: String, at location: StreamSourceLocation?) {
        if tests[id] == nil {
            tests[id] = TestObservation(runnerID: id, declaredLocation: location)
        } else if tests[id]?.declaredLocation == nil {
            tests[id]?.declaredLocation = location
        }
    }

    /// The observation for `id`, created if the stream reports a function it never listed.
    mutating func observe(_ id: String, _ update: (inout TestObservation) -> Void) {
        if tests[id] == nil {
            tests[id] = TestObservation(runnerID: id)
        }
        update(&tests[id, default: TestObservation(runnerID: id)])
    }

    /// E7: a suite's skip and cancellation reach the functions under it that never started;
    /// an issue recorded against a suite (by a suite trait's scope, say) reaches every function
    /// under it, as a failure in setup.
    mutating func propagateSuiteEvents() {
        for id in tests.keys {
            guard let test = tests[id], !test.skipped else {
                continue
            }
            let ancestors = suites.keys.filter { id.hasPrefix($0 + "/") }.sorted()
            for suite in ancestors {
                let location = suites[suite].flatMap(\.self)
                if !test.started {
                    if let messages = skippedSuites[suite], tests[id]?.suiteSkip == nil {
                        tests[id]?.suiteSkip = SuiteSkip(messages: messages, location: location)
                    }
                    if cancelledSuites.contains(suite) {
                        tests[id]?.suiteCancelled = true
                    }
                }
                for recorded in suiteIssues[suite] ?? [] {
                    tests[id]?.suiteIssues.append(SuiteIssue(recorded: recorded, suiteLocation: location))
                }
            }
        }
    }
}
