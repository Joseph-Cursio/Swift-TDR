import TDReviewCore

/// A body comparator that answers from a table keyed by the head test's name,
/// defaulting to `structural`. Stands in for the Swift profile's comparator.
struct FakeComparator: BodyComparator {
    var results: [String: BodyComparison] = [:]
    var fallback = BodyComparison(kind: .structural, direction: nil, reasons: ["fake structural"])

    func compare(base _: InventoryEntry, head: InventoryEntry) -> BodyComparison {
        results[head.key.name] ?? fallback
    }
}

/// Builders for classifier inputs. Default body hashes differ per name, so tests only
/// share a body when a fixture says so.
enum ClassificationFixture {
    static let module = "LedgerTests"
    static let suite = ["LedgerSuite"]

    static func key(_ name: String, module: String = module, suite: [String] = suite) -> TestKey {
        TestKey(module: module, suitePath: suite, name: name)
    }

    static func entry(
        _ name: String,
        module: String = module,
        suite: [String] = suite,
        file: String? = nil,
        line: Int = 10,
        framework: String = "swift-testing",
        body: String? = nil,
        isEmptyBody: Bool = false,
        traits: [String] = [],
        markers: [String] = [],
        arguments: ArgumentsFacts? = nil,
        flags: Set<RowFlag> = [],
        trialBudgets: [Int?] = []
    ) -> InventoryEntry {
        InventoryEntry(
            key: key(name, module: module, suite: suite),
            file: file ?? defaultFile(module: module, suite: suite),
            span: LineSpan(start: line, end: line + 3),
            framework: framework,
            bodyHash: body ?? "hash-\(name)",
            isEmptyBody: isEmptyBody,
            traits: traits,
            silenceMarkers: markers,
            arguments: arguments,
            body: BodyFacts(trialBudgets: trialBudgets),
            flags: flags
        )
    }

    /// A single array-literal collection: static count and element list (D8).
    static func arrayArguments(_ values: [String], parameters: String = "( x : Int )") -> ArgumentsFacts {
        ArgumentsFacts(
            text: "[" + values.joined(separator: ", ") + "]", caseCount: values.count, caseValues: values,
            cases: values, parameters: parameters
        )
    }

    /// Collections whose static count is known (or not) without an element list (D8).
    static func countedArguments(_ text: String, count: Int?) -> ArgumentsFacts {
        ArgumentsFacts(text: text, caseCount: count, caseValues: nil)
    }

    static func undiscovered(
        _ name: String,
        module: String = module,
        suite: [String] = suite,
        body: String? = nil,
        isEmptyBody: Bool = false
    ) -> UndiscoveredFunction {
        UndiscoveredFunction(
            key: key(name, module: module, suite: suite),
            file: defaultFile(module: module, suite: suite),
            bodyHash: body ?? "hash-undiscovered-\(name)",
            isEmptyBody: isEmptyBody
        )
    }

    static func item(
        _ text: String,
        module: String = module,
        file: String? = nil,
        kind: SupportItem.Kind = .declaration,
        suite: [String] = suite
    ) -> SupportItem {
        SupportItem(
            module: module,
            file: file ?? defaultFile(module: module, suite: suite),
            kind: kind,
            suitePath: suite,
            text: text
        )
    }

    static func path(
        _ path: String,
        _ pathClass: PathClass,
        module: String? = nil,
        change: ChangedPath.Change = .modified
    ) -> ChangedPath {
        ChangedPath(path: path, change: change, pathClass: pathClass, module: module)
    }

    static func classify(
        base: InventorySnapshot,
        head: InventorySnapshot,
        changedPaths: [ChangedPath] = [],
        comparator: FakeComparator = FakeComparator()
    ) -> ClassificationResult {
        ChangeClassifier(comparator: comparator).classify(base: base, head: head, changedPaths: changedPaths)
    }

    /// Classifies one entry pair as the only test in both snapshots.
    static func classifyPair(
        base: InventoryEntry,
        head: InventoryEntry,
        changedPaths: [ChangedPath] = [],
        comparator: FakeComparator = FakeComparator()
    ) -> ClassificationResult {
        classify(
            base: InventorySnapshot(entries: [base]),
            head: InventorySnapshot(entries: [head]),
            changedPaths: changedPaths,
            comparator: comparator
        )
    }

    private static func defaultFile(module: String, suite: [String]) -> String {
        "Tests/\(module)/\(suite.first ?? "Free").swift"
    }
}

extension ClassificationResult {
    /// The row with this head-or-base key name, for terse assertions.
    func row(_ name: String) -> ClassifiedRow? {
        rows.first { $0.key.name == name }
    }

    /// Class counts as a dictionary, for terse assertions.
    var countsByClass: [ChangeClass: Int] {
        Dictionary(uniqueKeysWithValues: classCounts.map { ($0.0, $0.1) })
    }
}
