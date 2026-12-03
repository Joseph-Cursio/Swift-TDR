/// One side's cause and the line that decided it, scrubbed of absolute paths.
public struct BuildCauseReading: Hashable, Sendable {
    /// The cause.
    public var cause: BuildCause
    /// The deciding line; nil when the evidence had no line at all.
    public var evidence: String?

    /// A reading of the given values.
    public init(cause: BuildCause, evidence: String?) {
        self.cause = cause
        self.evidence = evidence
    }
}
