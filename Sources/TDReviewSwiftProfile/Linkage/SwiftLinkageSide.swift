import TDReviewCore

/// One revision as WL-1's static linkage reads it (E45): its tests, the references of its test
/// and test-support files, each test target's helpers and its module reach.
struct SwiftLinkageSide {
    var revision: Revision
    /// The side's tests by key without ID-3's tie-breaker, in inventory order: several share one when they are
    /// in different files, in both branches of an `#if`, or overloads (E119).
    var entries: [TestKey: [InventoryEntry]]
    /// Package path → text, for the side's test and test-support Swift files.
    var sources: [String: String]
    var references: [String: SwiftFileReferences]
    /// Test module → its helpers (its own files and its SW-10 support targets' files).
    var helpers: [String: SwiftHelperIndex]
    /// `nil` under the convention fallback (D19): no module filter.
    var reach: ModuleReach?

    /// - Parameters:
    ///   - revision: Which side this is.
    ///   - analysis: The side's inventory, test sources and layout.
    ///   - supportFiles: The side's test-support Swift files (``SwiftCommittedFiles``).
    init(revision: Revision, analysis: SwiftRevisionAnalysis.Side, supportFiles: [SourceFile]) {
        self.revision = revision
        let all = analysis.snapshot.entries
        entries = Dictionary(grouping: all, by: \.key.withoutTieBreaker)
        var texts: [String: String] = [:]
        for file in analysis.sources + supportFiles where texts[file.path] == nil {
            texts[file.path] = file.contents
        }
        sources = texts
        let read = texts.mapValues(SwiftFileReferences.init(source:))
        references = read
        reach = SwiftModuleReach.reach(of: analysis.package)

        let layout = analysis.package.layout
        let indexes = texts.mapValues(SwiftDeclarationIndex.init(source:))
        let tests = Set(all.map { SwiftHelperDeclaration(file: $0.file, span: $0.span) })
        let testFiles = Set(analysis.sources.map(\.path))
        var files: [String: [String]] = [:]
        for file in analysis.sources {
            if let module = layout.testModule(forSwiftFile: file.path) {
                files[module, default: []].append(file.path)
            }
        }
        for file in supportFiles {
            for module in layout.classify(file.path).dependentTestModules {
                files[module, default: []].append(file.path)
            }
        }
        for entry in all where files[entry.key.module] == nil {
            files[entry.key.module] = []
        }
        helpers = files.mapValues { paths in
            let called = SwiftCalledTests(
                files: SwiftCalledTests.Files(tests: paths.filter(testFiles.contains), all: paths),
                references: read, sources: texts, tests: tests
            )
            return SwiftHelperIndex(files: paths, indexes: indexes, tests: tests, calledTests: called)
        }
    }

    /// The production modules `testModule` reaches on this side; `nil` when not filtered (the
    /// convention fallback, or a test module the manifest does not declare).
    func reach(of testModule: String) -> [String]? {
        reach?.modules(reachedBy: testModule)
    }

    /// The test a row calls `key`, declared on `span`. A row's tie-breaker is decided over both revisions
    /// (ID-3), so this side's own key may lack it: a test that gains a namesake at head keeps its base version.
    func entry(of key: TestKey, span: LineSpan?) -> InventoryEntry? {
        let named = (entries[key.withoutTieBreaker] ?? []).filter { entry in
            key.tieBreakerFile.map { $0 == entry.file } ?? true
        }
        return named.first { $0.span == span } ?? (span == nil || named.count == 1 ? named.first : nil)
    }

    /// The hunks the version of `key` on this side, declared on `span`, links, with the matched names;
    /// empty when the side has no such test.
    func matches(of key: TestKey?, span: LineSpan?, hunks: [ProductionHunk]) -> [HunkID: Set<String>] {
        guard let key, let entry = entry(of: key, span: span) else {
            return [:]
        }
        let names = SwiftReferenceCollector.names(of: entry, in: self)
        return SwiftStaticLinker.matches(names: names, hunks: hunks, side: revision, reach: reach(of: key.module))
    }
}
