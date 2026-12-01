/// EX-3: how a hybrid arm's workspace was made from the other revision's test tree.
public struct OverlaySummary: Hashable, Sendable, Codable {
    /// The test and test-support roots swapped in, sorted.
    public var swapped: [String]
    /// Loose test paths (in no target) swapped in.
    public var loosePaths: Int
    /// Targets whose sources were emptied in the workspace, sorted.
    public var emptied: [String]
    /// Targets whose rows read HARNESS-INCOMPATIBLE, sorted by name.
    public var gated: [GatedTarget]

    public init(swapped: [String], loosePaths: Int, emptied: [String], gated: [GatedTarget]) {
        self.swapped = swapped.sorted()
        self.loosePaths = loosePaths
        self.emptied = emptied.sorted()
        self.gated = gated.sorted { $0.name < $1.name }
    }
}
