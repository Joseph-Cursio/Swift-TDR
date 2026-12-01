/// EX-2, EX-6: the tests a hybrid arm ran, which its pure partner ran too.
public struct SelectionSummary: Hashable, Sendable, Codable {
    /// The hybrid arm the selection serves.
    public var hybrid: Arm
    /// The selected tests' keys in this arm's test tree, sorted.
    public var keys: [TestKey]
    /// `--hybrid-full`: the whole test tree, less gated and excluded tests.
    public var isFull: Bool

    public init(hybrid: Arm, keys: [TestKey], isFull: Bool) {
        self.hybrid = hybrid
        self.keys = keys.sorted()
        self.isFull = isFull
    }

    public func contains(_ key: TestKey) -> Bool {
        keys.contains(key)
    }
}
