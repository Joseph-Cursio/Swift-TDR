import RevidCore

/// EX-2, EX-6: the tests a hybrid arm runs, and that its pure partner runs with the same
/// patterns: anchored per-test patterns for each framework, and the selected keys.
struct TestSelection: Hashable, Sendable {
    /// The selected keys in this test tree (module, suite path and name).
    var keys: Set<TestKey>
    /// The selected rows' keys as the matrix spells them (with ID-3's tie-breaker), sorted.
    var rowKeys: [TestKey]
    /// Swift Testing patterns, one per test, sorted.
    var swiftTesting: [String]
    /// XCTest patterns, one per test, sorted.
    var xctest: [String]

    init(rowKeys: [TestKey], swiftTesting: [String], xctest: [String]) {
        self.rowKeys = rowKeys.sorted()
        self.keys = Set(rowKeys.map(Self.bare))
        self.swiftTesting = Array(Set(swiftTesting)).sorted()
        self.xctest = Array(Set(xctest)).sorted()
    }

    func contains(_ key: TestKey) -> Bool {
        keys.contains(Self.bare(key))
    }

    /// The key without its tie-breaker.
    static func bare(_ key: TestKey) -> TestKey {
        TestKey(module: key.module, suitePath: key.suitePath, name: key.name)
    }
}
