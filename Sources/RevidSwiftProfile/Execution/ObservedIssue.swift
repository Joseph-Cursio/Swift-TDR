/// One issue of a test, read for its outcome (SW-1, SW-1a, E1–E3).
struct ObservedIssue: Sendable {
    enum Kind: Sendable, Equatable {
        /// A recorded failure: an expectation, `#require`, `Issue.record`.
        case failure
        /// An error thrown out of the test (or its suite's `init`, or a trait's condition
        /// before it started): ERROR.
        case thrown
        /// Swift Testing's own `.timeLimit` issue: red, but neither thrown nor an assertion (E2).
        case timeLimit
        /// SW-1a: a non-intermittent `withKnownIssue` whose issue did not happen: XPASS.
        case knownIssueNotRecorded
        /// A known issue that happened: XFAIL.
        case known
        /// Not a failure and not known: a warning. It never changes the outcome.
        case warning
        /// `isFailure` or `isKnown` is missing: the issue cannot be read (NO-1).
        case unreadable
    }

    var kind: Kind
    var issue: StreamIssue
    var messages: [StreamMessage]
    /// Recorded against an enclosing suite rather than the test (E7).
    var fromSuite: Bool

    /// SW-1a, verified on Swift 6.4 by the M0 probe: the issue's first message.
    static let knownIssueNotRecordedMessage = "Known issue was not recorded"
    /// E2: the headline of a `.timeLimit` overrun, which is located at the test's declaration.
    static let timeLimitPrefix = "Time limit was exceeded"

    /// Reads one issue. `declared` is where the test (or, for a suite issue, the suite) is
    /// declared: an uncaught error is reported there (E2).
    init(_ recorded: RecordedIssue, declared: StreamSourceLocation?, fromSuite: Bool, beforeStart: Bool = false) {
        self.issue = recorded.issue
        self.messages = recorded.messages
        self.fromSuite = fromSuite
        guard recorded.issue.isReadable else {
            kind = .unreadable
            return
        }
        if recorded.issue.isFailure {
            let headline = messages.first?.text ?? ""
            if !recorded.issue.isKnown, headline == Self.knownIssueNotRecordedMessage {
                kind = .knownIssueNotRecorded
            } else if headline.hasPrefix(Self.timeLimitPrefix) {
                kind = .timeLimit
            } else if let location = recorded.issue.sourceLocation, let declared,
                      Self.sameLocation(location, declared) {
                kind = .thrown
            } else if recorded.issue.sourceLocation == nil, beforeStart {
                // A trait's condition that throws records an unlocated issue and the test never starts.
                kind = .thrown
            } else {
                kind = .failure
            }
        } else {
            kind = recorded.issue.isKnown ? .known : .warning
        }
    }

    /// Same file, line and column.
    static func sameLocation(_ lhs: StreamSourceLocation, _ rhs: StreamSourceLocation) -> Bool {
        guard lhs.line != nil, lhs.column != nil else {
            return false
        }
        let sameFile = (lhs.filePath != nil && lhs.filePath == rhs.filePath)
            || (lhs.fileID != nil && lhs.fileID == rhs.fileID)
        return sameFile && lhs.line == rhs.line && lhs.column == rhs.column
    }
}
