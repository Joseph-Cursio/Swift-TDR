/// Everything one channel reported for one run, normalised (§11.1 `run`, NO-1).
public struct RunReading: Hashable, Sendable, Codable {
    /// The channel, e.g. `swift-testing-event-stream` or `xctest-xunit`.
    public var channel: String
    /// The pinned channel version that was read (SW-2), if the channel has versions.
    public var channelVersion: String?
    public var capabilities: CapabilityFlags
    /// Sorted (NFR-1).
    public var tests: [TestRunResult]
    public var processes: [ProcessSegment]
    /// Things the reader could not map cleanly, sorted.
    public var warnings: [String]
    /// E124: what the channel's file held in other versions, if anything.
    public var unread: UnreadRecords?

    public init(
        channel: String,
        channelVersion: String?,
        capabilities: CapabilityFlags,
        tests: [TestRunResult],
        processes: [ProcessSegment],
        warnings: [String],
        unread: UnreadRecords? = nil
    ) {
        self.channel = channel
        self.channelVersion = channelVersion
        self.capabilities = capabilities
        self.tests = tests.sorted(by: TestRunResult.precedes)
        self.processes = processes
        self.warnings = warnings.sorted()
        self.unread = unread
    }

    /// Tests the run gave no outcome, for isolated reruns (EX-9).
    public var unresolved: [TestRunResult] {
        tests.filter { $0.unresolved != nil }
    }
}
