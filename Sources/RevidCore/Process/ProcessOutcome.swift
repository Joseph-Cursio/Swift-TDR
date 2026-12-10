/// What a supervised process did.
public struct ProcessOutcome: Hashable, Sendable {
    public var termination: ProcessTermination
    /// The watchdog fired: the process printed nothing for its inactivity timeout, so its
    /// descendants were killed (and, if it did not then exit, the process too).
    public var timedOut: Bool
    public var logPath: String
    /// E111: when the watchdog fired, in wall-clock seconds since 1970 (`nil` when it did not), so a reader
    /// can tell what the command started after its descendants were killed.
    public var stoppedAt: Double?

    public init(termination: ProcessTermination, timedOut: Bool, logPath: String, stoppedAt: Double? = nil) {
        self.termination = termination
        self.timedOut = timedOut
        self.logPath = logPath
        self.stoppedAt = stoppedAt
    }
}
