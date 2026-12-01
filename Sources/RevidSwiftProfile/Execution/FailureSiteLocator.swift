import RevidCore

/// NO-3: where a recorded failure sits relative to its test body, from the arm's own
/// inventory: inside the test's declaration → `assertion`; inside setup code
/// (``SetupSpanFinder``) → `setup`; anywhere else → `outside` (E8).
public struct FailureSiteLocator: Sendable {
    private struct Place: Hashable {
        var module: String
        var suitePath: [String]
        var name: String
        var file: String
    }

    private var testSpans: [Place: LineSpan] = [:]
    private var setupSpans: [String: [LineSpan]] = [:]

    /// `entries` are the arm's inventory (file paths relative to the package root);
    /// `setupSpans` the setup code of each test file, by the same paths.
    public init(entries: [InventoryEntry], setupSpans: [String: [LineSpan]]) {
        for entry in entries {
            testSpans[Self.place(entry.key, file: entry.file)] = entry.span
        }
        self.setupSpans = setupSpans
    }

    /// The locator for an arm's inventory and its test sources.
    public init(entries: [InventoryEntry], sources: [SourceFile]) {
        var spans: [String: [LineSpan]] = [:]
        for source in sources {
            let found = SetupSpanFinder.spans(in: source.contents)
            if !found.isEmpty { spans[source.path] = found }
        }
        self.init(entries: entries, setupSpans: spans)
    }

    /// Whether the inventory has the test declared in `file`.
    public func knows(_ key: TestKey, file: String) -> Bool {
        testSpans[Self.place(key, file: file)] != nil
    }

    /// A test's place, ignoring any tie-breaker already on its key (ID-3).
    private static func place(_ key: TestKey, file: String) -> Place {
        Place(module: key.module, suitePath: key.suitePath, name: key.name, file: file)
    }

    /// The site of a failure at `location` for the test `key` declared in `file`.
    public func site(of location: IssueLocation?, test key: TestKey, file: String?) -> FailureSite {
        guard let location else {
            return .outside
        }
        if let file,
           let span = testSpans[Self.place(key, file: file)],
           location.path == file, (span.start...span.end).contains(location.line) {
            return .assertion
        }
        let inSetup = setupSpans[location.path]?.contains { ($0.start...$0.end).contains(location.line) } ?? false
        return inSetup ? .setup : .outside
    }
}
