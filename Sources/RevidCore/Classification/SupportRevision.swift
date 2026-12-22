/// D9: what one revision declares, as ``SupportItemReach`` and ``SuiteCounterparts`` read it. Type and file presence
/// come from the snapshot: entries, undiscovered candidates and support items. A type that is only an empty shell
/// at a revision is not seen there.
struct SupportRevision {
    /// A suite, or any enclosing suite prefix, within one module.
    struct SuiteID: Hashable {
        var module: String
        var path: [String]
    }

    /// A folded assertion helper (E106), which is no support item.
    private struct FoldedID: Hashable {
        var module: String
        var name: String
        var textHash: String
    }

    let items: [SupportItem]
    let itemCounts: [SupportAnalysis.ItemSignature: Int]
    /// Every suite path and its prefixes, of an entry, an undiscovered candidate or a support item.
    let suites: Set<SuiteID>
    /// The test suites: the suite paths (not their prefixes) of the entries and undiscovered candidates.
    let testSuites: Set<SuiteID>
    let files: Set<String>
    private let foldedHelpers: Set<FoldedID>
    /// The files that declare a folded helper, by its module and spelled name.
    private let filesByFoldedHelper: [[String]: Set<String>]

    init(_ snapshot: InventorySnapshot) {
        items = snapshot.supportItems
        itemCounts = Dictionary(items.map { (SupportAnalysis.ItemSignature($0), 1) }, uniquingKeysWith: +)
        let keys = snapshot.entries.map(\.key) + snapshot.undiscovered.map(\.key)
        let tests = Set(keys.map { SuiteID(module: $0.module, path: $0.suitePath) })
        testSuites = tests.filter { !$0.path.isEmpty }
        let paths = tests.union(items.map { SuiteID(module: $0.module, path: $0.suitePath) })
        suites = Set(paths.flatMap(Self.prefixes))
        files = Set(snapshot.entries.map(\.file) + snapshot.undiscovered.map(\.file) + items.map(\.file))
        var (folded, filesByFolded) = (Set<FoldedID>(), [[String]: Set<String>]())
        for entry in snapshot.entries {
            for helper in entry.fold?.helpers ?? [] {
                folded.insert(FoldedID(module: entry.key.module, name: helper.name, textHash: helper.textHash))
                filesByFolded[[entry.key.module, helper.name], default: []].insert(helper.file)
            }
        }
        foldedHelpers = folded
        filesByFoldedHelper = filesByFolded
    }

    /// The files of the folded helpers that `other` folds too.
    func foldedHelperFiles(sharedWith other: Self) -> Set<String> {
        Set(filesByFoldedHelper.filter { other.filesByFoldedHelper[$0.key] != nil }.flatMap(\.value))
    }

    /// How many items have `signature`; a folded assertion helper with its text counts as one.
    func count(of signature: SupportAnalysis.ItemSignature) -> Int {
        if let count = itemCounts[signature] { return count }
        guard !foldedHelpers.isEmpty, signature.kind == .declaration else { return 0 }
        let textHash = ContentHash.sha256(signature.text)
        let suite = signature.suitePath.joined(separator: ".") + "."
        return foldedHelpers.contains { helper in
            helper.module == signature.module && helper.textHash == textHash && helper.name.hasPrefix(suite)
                && !helper.name.dropFirst(suite.count).contains(".")
        } ? 1 : 0
    }

    /// `suite` and every type around it, the module's file scope included, outermost first.
    static func prefixes(of suite: SuiteID) -> [SuiteID] {
        (0...suite.path.count).map { SuiteID(module: suite.module, path: Array(suite.path.prefix($0))) }
    }
}
