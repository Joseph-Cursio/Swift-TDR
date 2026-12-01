/// Why a run gave a test no outcome: it is left for an isolated rerun (EX-9, SW-19), which
/// turns it into CRASH, TIMEOUT, a behavioural outcome or UNATTRIBUTED.
public enum UnresolvedReason: String, Hashable, Sendable, Codable {
    /// The test had started when its process died.
    case startedWhenProcessDied = "started-when-process-died"
    /// The test had not started when its process died.
    case notStartedWhenProcessDied = "not-started-when-process-died"
}
