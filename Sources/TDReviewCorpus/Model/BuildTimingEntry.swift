/// One pull request's measurements in `build-timing.json`: wall seconds of the TD-Review process, the
/// seconds the machine slept inside them (E95), and TD-Review's own timing block verbatim (E94).
public struct BuildTimingEntry: Codable, Hashable, Sendable {
    /// `owner/name#N`.
    public var id: String
    /// The batch that built it.
    public var batch: Int
    /// The TD-Review process's wall seconds, to the millisecond.
    public var wallSeconds: Double
    /// The seconds the machine slept while TD-Review ran; absent when it did not sleep.
    public var suspendedSeconds: Double?
    /// The report's `timing` block, as TD-Review wrote it; absent when the report had none.
    public var timing: JSONValue?

    /// An entry of the given values.
    public init(id: String, batch: Int, wallSeconds: Double, suspendedSeconds: Double?, timing: JSONValue?) {
        self.id = id
        self.batch = batch
        self.wallSeconds = wallSeconds
        self.suspendedSeconds = suspendedSeconds
        self.timing = timing
    }
}
