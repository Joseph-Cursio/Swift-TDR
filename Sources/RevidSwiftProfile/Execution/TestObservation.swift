/// Everything one process's stream said about one test function (SW-1).
struct TestObservation: Sendable {
    var runnerID: String
    /// From the test record: where the runner says the test is declared. An uncaught error
    /// is reported at exactly this location (E2).
    var declaredLocation: StreamSourceLocation?
    var started = false
    /// A function-level `testEnded`; a parameterised test ends once, after its cases.
    var ended = false
    var skipped = false
    var cancelled = false
    var issues: [RecordedIssue] = []
    /// Issues recorded against an enclosing suite before this test started (E7).
    var suiteIssues: [SuiteIssue] = []
    /// The `testSkipped` messages: the skip's evidence (NO-2).
    var skipMessages: [StreamMessage] = []
    /// An enclosing suite was skipped (E7), with that suite's skip message and location.
    var suiteSkip: SuiteSkip?
    /// An enclosing suite was cancelled before this test started (E7).
    var suiteCancelled = false
    /// Event kinds the reader does not know, recorded against this test (NO-1).
    var unknownEvents: [String] = []

    init(runnerID: String, declaredLocation: StreamSourceLocation? = nil) {
        self.runnerID = runnerID
        self.declaredLocation = declaredLocation
    }
}
