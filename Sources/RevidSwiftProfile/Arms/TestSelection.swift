import RevidCore

/// EX-2, EX-6: the tests a hybrid arm runs, and that its pure partner runs with the same
/// patterns: anchored per-test patterns for each framework, and the selected keys.
struct TestSelection: Hashable, Sendable {
    /// One selected test: the pattern that selects it, its key, and the file its test is declared in
    /// when the pattern selects only that file's test (a whole runner ID for a row with ID-3's
    /// tie-breaker, E104); `nil` when it selects every test with the key's module, suite path and name.
    struct Pattern: Hashable, Sendable {
        var pattern: String
        var key: TestKey
        var file: String?

        init(_ pattern: String, key: TestKey, file: String? = nil) {
            self.pattern = pattern
            self.key = key
            self.file = file
        }

        /// The test as a batch holds it: the bare key, with `file` as its tie-breaker when there is one.
        var member: TestKey {
            var test = TestSelection.bare(key)
            test.tieBreakerFile = file
            return test
        }
    }

    /// The selected keys in this test tree (module, suite path and name).
    var keys: Set<TestKey>
    /// The selected rows' keys as the matrix spells them (with ID-3's tie-breaker), sorted.
    var rowKeys: [TestKey]
    /// Swift Testing patterns, sorted: one per test, less those a namesake's prefix pattern covers.
    var swiftTesting: [String]
    /// XCTest patterns, one per test, sorted.
    var xctest: [String]
    /// E104: the tests each pattern was built for (``Pattern/member``), so an EX-2 batch knows its own.
    private var patternKeys: [String: Set<TestKey>]

    init(rowKeys: [TestKey], swiftTesting: [Pattern], xctest: [Pattern]) {
        let testing = Self.withoutCovered(swiftTesting)
        self.rowKeys = rowKeys.sorted()
        self.keys = Set(rowKeys.map(Self.bare))
        self.swiftTesting = Array(Set(testing.map(\.pattern))).sorted()
        self.xctest = Array(Set(xctest.map(\.pattern))).sorted()
        var owners: [String: Set<TestKey>] = [:]
        for selected in testing + xctest {
            owners[selected.pattern, default: []].insert(selected.member)
        }
        self.patternKeys = owners
    }

    /// E104 (#38): a whole runner ID is left out when a namesake's prefix pattern already selects its test
    /// (ID-3's ties, one with no reading that has a source location): cut into another batch, it would run the
    /// test and hold it a second time. Both patterns are escaped literals anchored at the start, and only a
    /// prefix pattern has no end anchor, so the one that starts with the other selects a subset of its tests.
    private static func withoutCovered(_ patterns: [Pattern]) -> [Pattern] {
        let byKey = Dictionary(grouping: patterns) { bare($0.key) }
        return patterns.filter { selected in
            !(byKey[bare(selected.key)] ?? []).contains { other in
                other.pattern != selected.pattern && selected.pattern.hasPrefix(other.pattern)
            }
        }
    }

    func contains(_ key: TestKey) -> Bool {
        keys.contains(Self.bare(key))
    }

    /// EX-2, E104: `framework`'s patterns cut into `--filter` batches of at most `limit` bytes
    /// (``SwiftTestFilter/batches(_:limit:)``), each with the tests its patterns were built for: the
    /// only tests a batch with no readable results may leave pending.
    func batches(_ framework: String, limit: Int = SwiftTestFilter.batchLimit) -> [FilterBatch] {
        let patterns = framework == SwiftArmRunner.xctest ? xctest : swiftTesting
        return SwiftTestFilter.groups(patterns, limit: limit).map { group in
            FilterBatch(
                filter: group.joined(separator: "|"),
                keys: group.reduce(into: Set<TestKey>()) { $0.formUnion(patternKeys[$1] ?? []) }
            )
        }
    }

    /// The key without its tie-breaker.
    static func bare(_ key: TestKey) -> TestKey {
        TestKey(module: key.module, suitePath: key.suitePath, name: key.name)
    }
}
