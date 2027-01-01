import TDReviewCore

/// One `swift test` process: how it ended and where it wrote.
struct Invocation {
    /// `nil` when the process could not be started.
    var outcome: ProcessOutcome?
    var channelFile: String
    var logPath: String
}
