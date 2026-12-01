import RevidCore

/// One revision as WL-1's static linkage reads it (E45): its tests, the references of its test
/// and test-support files, each test target's helpers and its module reach.
struct SwiftLinkageSide {
    var revision: Revision
    var entries: [TestKey: InventoryEntry]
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
        var byKey: [TestKey: InventoryEntry] = [:]
        for entry in analysis.snapshot.entries where byKey[entry.key] == nil {
            byKey[entry.key] = entry
        }
        entries = byKey
        var texts: [String: String] = [:]
        for file in analysis.sources + supportFiles where texts[file.path] == nil {
            texts[file.path] = file.contents
        }
        sources = texts
        references = texts.mapValues(SwiftFileReferences.init(source:))
        reach = SwiftModuleReach.reach(of: analysis.package)

        let layout = analysis.package.layout
        let indexes = texts.mapValues(SwiftDeclarationIndex.init(source:))
        let tests = Set(byKey.values.map { SwiftHelperDeclaration(file: $0.file, span: $0.span) })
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
        for entry in byKey.values where files[entry.key.module] == nil {
            files[entry.key.module] = []
        }
        helpers = files.mapValues { SwiftHelperIndex(files: $0, indexes: indexes, tests: tests) }
    }

    /// The production modules `testModule` reaches on this side; `nil` when not filtered (the
    /// convention fallback, or a test module the manifest does not declare).
    func reach(of testModule: String) -> [String]? {
        reach?.modules(reachedBy: testModule)
    }

    /// The hunks the version of `key` on this side links, with the matched names; empty when the
    /// side has no such test.
    func matches(of key: TestKey?, hunks: [ProductionHunk]) -> [HunkID: Set<String>] {
        guard let key, let entry = entries[key] else {
            return [:]
        }
        let names = SwiftReferenceCollector.names(of: entry, in: self)
        return SwiftStaticLinker.matches(names: names, hunks: hunks, side: revision, reach: reach(of: key.module))
    }
}
