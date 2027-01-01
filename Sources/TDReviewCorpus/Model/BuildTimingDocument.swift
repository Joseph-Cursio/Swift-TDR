/// `draws/<name>/build-timing.json`: the build's measurements, kept apart from `build.json` so the
/// deterministic record never carries a time (NFR-1). Entries follow the draw's order.
public struct BuildTimingDocument: Codable, Hashable, Sendable {
    /// The draw's name.
    public var name: String
    /// The machine of the first batch.
    public var machine: MachineInfo
    /// Every batch, in order.
    public var batches: [BuildBatch]
    /// One entry per pull request TD-Review ran, in the draw's order.
    public var prs: [BuildTimingEntry]

    /// A document of the given values.
    public init(name: String, machine: MachineInfo, batches: [BuildBatch] = [], prs: [BuildTimingEntry] = []) {
        self.name = name
        self.machine = machine
        self.batches = batches
        self.prs = prs
    }
}
