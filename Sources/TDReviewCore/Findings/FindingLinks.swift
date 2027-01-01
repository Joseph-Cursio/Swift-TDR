/// A finding's links to other rows (FI-6): X1r's replacement specs and split partners.
public struct FindingLinks: Hashable, Sendable, Codable {
    /// Sorted.
    public var replacement: [TestKey]
    /// Sorted.
    public var split: [TestKey]

    public init(replacement: [TestKey] = [], split: [TestKey] = []) {
        self.replacement = Array(Set(replacement)).sorted()
        self.split = Array(Set(split)).sorted()
    }

    public var isEmpty: Bool {
        replacement.isEmpty && split.isEmpty
    }
}
