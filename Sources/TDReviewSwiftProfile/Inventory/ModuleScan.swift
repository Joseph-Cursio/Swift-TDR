import SwiftSyntax
import TDReviewCore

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
    /// D6: the `test*` methods of types that hold no tests, for ``RenamedClassScan``.
    private(set) var plainTestMethods: [UndiscoveredFunction] = []
    private var inherited: [(entry: InventoryEntry, function: FunctionDeclSyntax)] = []
    private let files: [(path: String, tree: SourceFileSyntax)]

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
    /// classes whatever they inherit from (D6, ``UnbuiltTestScan``), and superclasses named in `plainSuperclasses`,
    /// which the target doesn't declare, as no test classes (D21, ``OutsideSuperclassScan``).
    init(
        module: String,
        files: [(path: String, tree: SourceFileSyntax)],
        formerXCTestClasses: Set<String> = [],
        plainSuperclasses: Set<String> = []
    ) {
        self.module = module
        self.files = files
        var typeIndex = ModuleTypeIndexer.index(files)
        if !plainSuperclasses.isEmpty {
            typeIndex.setPlainSuperclasses(plainSuperclasses)
        }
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
            plainTestMethods += visitor.plainTestMethods
        }
        inherited = InheritedXCTestEntries.entries(module: module, index: index, records: records)
    }

    /// D9, D21: without the support declarations that `files` give the types at `paths` and that the target doesn't
    /// have at the `other` revision (``LookedUpClassItems``).
    func removingSupport(of paths: Set<String>, in files: Set<String>, unlessIn other: Self?) -> Self {
        let there = Set(other?.supportItems ?? [])
        // The visitor lists a support item and its context declaration together.
        let kept = supportItems.indices.filter { offset in
            let item = supportItems[offset]
            return !paths.contains(ModuleTypeIndex.key(item.suitePath)) || !files.contains(item.file)
                || there.contains(item)
        }
        var scan = self
        scan.supportItems = kept.map { supportItems[$0] }
        scan.declarations = kept.map { declarations[$0] }
        return scan
    }

    /// D6: the XCTest methods declared in the class at `path`, not those it inherits.
    func xctestMethods(ofClass path: String) -> [InventoryEntry] {
        declared.filter { $0.framework == "xctest" && ModuleTypeIndex.key($0.key.suitePath) == path }
    }

    /// D6: whether a test or a declaration of the target names `method`. A list of tests for XCTest on Linux
    /// (`allTests`, `__allTests`) names every one and runs none by itself.
    func uses(_ method: String) -> Bool {
        references.contains { $0.names.contains(method) } || declarations.contains { declaration in
            declaration.references.names.contains(method)
                && !declaration.names.contains { $0.contains("allTests") }
        }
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
    /// test moved. With `readingHelperCalls`, for classification, calls of other functions that hold an assertion are
    /// assertions too (E139).
    func inventory(
        folding folded: [AssertionHelperCandidate] = [],
        readingHelperCalls: Bool = false,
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
        let asserting = AssertingFunctions(files: readingHelperCalls ? files : [])
        func entry(_ original: InventoryEntry, function: FunctionDeclSyntax, references: ContextReferences)
            -> InventoryEntry {
            let called = references.names.sorted().compactMap { byName[$0] }
            guard let body = function.body, !called.isEmpty else {
                let checks = asserting.named(in: references.names, except: byName.keys)
                let applied = context.applying(to: original, references: references)
                return AssertionHelperFolding.readingCalls(applied, function: function, asserting: checks)
            }
            let reached = called.reduce(into: references) { $0.formUnion($1.declaration.references) }
            let foldedEntry = AssertionHelperFolding.folded(
                original, function: function, body: body, helpers: called,
                asserting: asserting.named(in: reached.names, except: byName.keys)
            )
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
        addImports(to: &inventory)
        inventory.undiscovered = undiscovered
        inventory.supportItems = supportItems.filter { item in
            item.kind != .declaration || !isFolded(names: item.names, suitePath: item.suitePath)
        }
        inventory.assumedClassCount = index.assumedClasses.count
        inventory.foldedHelperCount = Set(inventory.entries.compactMap(\.fold).flatMap(\.helpers).map(\.name)).count
        return inventory
    }

    /// E138, E146: what each file imports, for the target and for each test the file declares.
    private func addImports(to inventory: inout ModuleInventory) {
        inventory.imports = index.imports.mapValues { imported in
            imported.all.sorted { $0.text < $1.text }.map { one in
                var named = one
                named.target = module
                return named
            }
        }
        for offset in inventory.entries.indices {
            inventory.entries[offset].imports = inventory.imports[inventory.entries[offset].file] ?? []
        }
    }
}
