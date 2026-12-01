/// What a supervised process did.
public struct ProcessOutcome: Hashable, Sendable {
    public var termination: ProcessTermination
    /// The watchdog fired: the process printed nothing for its inactivity timeout, so its
    /// descendants were killed (and, if it did not then exit, the process too).
    public var timedOut: Bool
    public var logPath: String

    public init(termination: ProcessTermination, timedOut: Bool, logPath: String) {
        self.termination = termination
        self.timedOut = timedOut
        self.logPath = logPath
    }
}
