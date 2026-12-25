import RevidCore
import SwiftSyntax

/// One test target read once: every declaration the visitor found, with the syntax kept so the
/// target's inventory can be built with or without folded assertion helpers (E106). ``inventory(folding:)``
/// with no helpers is ID-1's inventory (``ModuleInventory``).
struct ModuleScan {
    let module: String
    let index: ModuleTypeIndex
    private var declared: [InventoryEntry] = []
    private var declaredTests: [DeclaredTest] = []
    private var references: [ContextReferences] = []
    private var declarations: [ContextDeclaration] = []
    private var undiscovered: [UndiscoveredFunction] = []
    private var supportItems: [SupportItem] = []
    private var records: [XCTestMethodRecord] = []
    private var helpers: [HelperDeclaration] = []
    private var protocolMemberNames: [String] = []
    private var inherited: [(entry: InventoryEntry, function: FunctionDeclSyntax)] = []

    /// Every test, before ID-3's tie-breakers.
    var tests: [InventoryEntry] { declared + inherited.map(\.entry) }

    /// E106 (#48): the functions that the target calls and another module declares, since what the name finds where the
    /// call is written, if anything, can't be what it calls. And XCTest's assertions.
    var outsideNames: Set<String> {
        let lookup = LexicalLookup(declarations: declarations, index: index, suites: index.suitePaths)
        let ownNames = Set(declarations.flatMap(\.names))
        var outside = AssertionRecognizer.xctestFunctions
        func add(_ callsByName: [String: Set<BareCall>], at site: LexicalLookup.Site) {
            for (name, calls) in callsByName where !outside.contains(name) {
                let group = ownNames.contains(name) ? lookup.resolve(.bare(name), at: site) : LexicalLookup.Group()
                if !calls.allSatisfy({ lookup.mayBe($0, of: group) }) { outside.insert(name) }
            }
        }
        for (offset, entry) in declared.enumerated() {
            let site = LexicalLookup.Site(suitePath: entry.key.suitePath, file: entry.file)
            add(references[offset].calls, at: site)
        }
        for declaration in declarations {
            let site = LexicalLookup.Site(suitePath: declaration.suitePath, file: declaration.file)
            add(declaration.references.calls, at: site)
        }
        return outside
    }

    /// What a test-support target's own names reach (SW-10, ``TargetSurroundings``).
    var reach: LexicalReach { LexicalReach(declarations: declarations, index: index, suites: index.suitePaths) }

    /// `files` are the target's parsed files, in path order. `formerXCTestClasses` are read as XCTest
    /// classes whatever they inherit from (D6, ``UnbuiltTestScan``).
    init(
        module: String,
        files: [(path: String, tree: SourceFileSyntax)],
        formerXCTestClasses: Set<String> = []
    ) {
        self.module = module
        var typeIndex = ModuleTypeIndexer.index(files)
        typeIndex.treatAsXCTestClasses(formerXCTestClasses)
        index = typeIndex
        for file in files {
            let visitor = TestDeclarationVisitor(module: module, file: file.path, tree: file.tree, index: index)
            visitor.walk(file.tree)
            declared += visitor.entries
            declaredTests += visitor.declaredTests
            references += visitor.entryReferences
            undiscovered += visitor.undiscovered
            supportItems += visitor.supportItems
            declarations += visitor.contextDeclarations
            records += visitor.xctestMethods
            helpers += visitor.helperDeclarations
            protocolMemberNames += visitor.protocolMemberNames
        }
        inherited = InheritedXCTestEntries.entries(module: module, index: index, records: records)
    }

    /// E106: the helpers that qualify structurally in this target at this revision.
    func candidates() -> [AssertionHelperID: AssertionHelperCandidate] {
        AssertionHelperQualifier.candidates(in: AssertionHelperQualifier.Module(
            name: module,
            helpers: helpers,
            tests: declaredTests,
            testKeys: declared.map(\.key),
            testReferences: references,
            declarations: declarations,
            protocolMemberNames: protocolMemberNames,
            typeNames: index.declarations.keys.sorted().compactMap { $0.split(separator: ".").last.map(String.init) }
        ))
    }

    /// The target's inventory with `folded` (this target's agreed helpers, E106) counted in their
    /// callers' bodies: each caller's entry is folded (``AssertionHelperFolding``) and reaches what the
    /// helper refers to, and the helper is neither a support item (no D9 cause) nor a context
    /// declaration (SW-14). With no helpers it is ID-1's inventory. `suites` are the types that hold tests at the
    /// other revision (``LexicalReach``), `outsideNames` base's, and `surroundings` what is around the target when a
    /// test moved.
    func inventory(
        folding folded: [AssertionHelperCandidate] = [],
        suites: Set<String> = [],
        outsideNames: Set<String> = [],
        surroundings: TargetSurroundings = TargetSurroundings()
    ) -> ModuleInventory {
        var byName: [String: AssertionHelperCandidate] = [:]
        for candidate in folded where candidate.id.module == module {
            byName[candidate.id.name] = candidate
        }
        func isFolded(names: [String], suitePath: [String]) -> Bool {
            names.count == 1 && byName[names[0]]?.id.suitePath == suitePath
        }
        let kept = declarations.filter { !isFolded(names: $0.names, suitePath: $0.suitePath) }
        let allSuites = suites.union(index.suitePaths)
        func reach(_ declarations: [ContextDeclaration]) -> LexicalReach {
            LexicalReach(
                declarations: declarations, index: index, suites: allSuites, outsideNames: outsideNames,
                surroundings: surroundings
            )
        }
        var context = TestContextBuilder(declarations: kept, index: index, lexical: reach(kept))
        let lexical = byName.isEmpty ? nil : reach(declarations)
        func entry(_ original: InventoryEntry, function: FunctionDeclSyntax, references: ContextReferences)
            -> InventoryEntry {
            let called = references.names.sorted().compactMap { byName[$0] }
            guard let body = function.body, !called.isEmpty else {
                return context.applying(to: original, references: references)
            }
            var reached = references
            for helper in called {
                reached.formUnion(helper.declaration.references)
            }
            let foldedEntry = AssertionHelperFolding.folded(original, function: function, body: body, helpers: called)
            var applied = context.applying(to: foldedEntry, references: reached)
            // #42: with the folded helpers, for a test whose old and new suite don't both fold one.
            applied.reachedSupport = lexical?.reached(by: original, references: references) ?? []
            return applied
        }
        var inventory = ModuleInventory()
        inventory.entries = declared.indices.map { offset in
            entry(declared[offset], function: declaredTests[offset].function, references: references[offset])
        }
        inventory.entries += inherited.map { inheritedEntry, function in
            entry(inheritedEntry, function: function, references: ContextReferenceVisitor.references(of: function))
        }
        inventory.undiscovered = undiscovered
        inventory.supportItems = supportItems.filter { item in
            item.kind != .declaration || !isFolded(names: item.names, suitePath: item.suitePath)
        }
        inventory.assumedClassCount = index.assumedClassCount
        let callers = inventory.entries.compactMap(\.fold).flatMap(\.helpers).map(\.name)
        inventory.foldedHelperCount = Set(callers).count
        return inventory
    }
}
