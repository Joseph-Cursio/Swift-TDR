/// E124: what a channel's file held in versions the profile does not read (SW-2): enough to say which tests have no
/// result for that reason, and nothing of their outcomes.
public struct UnreadRecords: Hashable, Sendable, Codable {
    /// Sorted.
    public var versions: [String]
    /// The test modules that listed their tests in such a version, sorted; `nil` when a record does not say.
    public var modules: [String]?
    /// A process that wrote such a version ended before its run did.
    public var endedEarly: Bool

    public init(versions: [String], modules: [String]?, endedEarly: Bool) {
        self.versions = versions.sorted()
        self.modules = modules?.sorted()
        self.endedEarly = endedEarly
    }
}
