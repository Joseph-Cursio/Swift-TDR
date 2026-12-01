/// How a supervised process ended.
public enum ProcessTermination: Hashable, Sendable, Codable {
    /// It exited with a status.
    case exited(Int32)
    /// A signal ended it.
    case signalled(Int32)

    /// `exit 0`.
    public var succeeded: Bool { self == .exited(0) }
}
