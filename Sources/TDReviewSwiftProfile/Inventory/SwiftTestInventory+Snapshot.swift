import SwiftParser
import SwiftSyntax
import TDReviewCore

extension SwiftTestInventory {
    /// The full static inventory of one revision from its test-target sources:
    /// tests (collisions resolved, ID-3), undiscovered candidates (D6) and support
    /// items (D9). `files` are paths relative to the package root; test-target membership
    /// follows the SwiftPM convention (``SwiftPackageLayout/conventional``): only files under
    /// `Tests/<Target>/` are read, and the target directory names the module.
    public static func snapshot(of files: [SourceFile]) -> InventorySnapshot {
        snapshot(of: files, layout: .conventional)
    }

    /// The inventory with test-target membership and module given by `testModule` for each
    /// path (`nil`: not inventoried). Backs ``snapshot(of:layout:)`` (D19).
    ///
    /// Each file is parsed once. The files of one module are read together, so a type's
    /// suite markers, XCTest superclasses and extensions reach across files (D4, D21). The
    /// result does not depend on the order of `files` (NFR-1). When a class was accepted
    /// as an XCTest class only because its superclass is outside the target, the snapshot
    /// carries a note with the count (D21, NFR-23).
    static func snapshot(of files: [SourceFile], testModule: (String) -> String?) -> InventorySnapshot {
        snapshot(of: RevisionScan(files: parsed(files, testModule: testModule)).modules.map { $0.inventory() })
    }

    /// E106: both revisions' inventories with the assertion helpers they agree on folded into
    /// their callers (``AssertionHelperFolding``). A helper folds when it qualifies structurally
    /// at both revisions (``AssertionHelperQualifier``, keyed by module, suite path and name) and
    /// has an assertion recognised by form at either; anything else stays D9 support at both, as
    /// in ``snapshot(of:testModule:)``. Each snapshot then notes how many helpers it folded.
    /// D6: each also lists what its unbuilt files declare, and head's what the classes that were
    /// XCTest classes at base still do (``UnbuiltTestScan``).
    static func snapshots(
        base: RevisionFiles, head: RevisionFiles
    ) -> (base: InventorySnapshot, head: InventorySnapshot) {
        snapshots(
            base: base, baseScan: RevisionScan(files: parsed(base.built, testModule: base.testModule)),
            head: head, headScan: RevisionScan(files: parsed(head.built, testModule: head.testModule))
        ) { _ in ([:], [:]) }
    }

    /// The same for classification, with what the package's other files say where a row depends on it: the superclasses
    /// the test targets don't declare (D21, ``OutsideSuperclassScan``), and what is around the targets that a test
    /// moved between (D9, ``SurroundingsReader``).
    static func snapshots(
        base: RevisionFiles, head: RevisionFiles, package: PackageSwiftFiles
    ) throws -> (base: InventorySnapshot, head: InventorySnapshot) {
        var baseScan = RevisionScan(files: parsed(base.built, testModule: base.testModule))
        var headScan = RevisionScan(files: parsed(head.built, testModule: head.testModule))
        try OutsideSuperclassScan.apply(base: &baseScan, head: &headScan, package: package)
        return try snapshots(
            base: base, baseScan: baseScan, head: head, headScan: headScan,
            surroundings: SurroundingsReader(package: package).read
        )
    }

    /// `surroundings` is asked only when a test moved to another target.
    private static func snapshots(
        base: RevisionFiles,
        baseScan: RevisionScan,
        head: RevisionFiles,
        headScan: RevisionScan,
        surroundings: (Set<TargetMove>) throws -> (base: SurroundingsReader.ByTarget, head: SurroundingsReader.ByTarget)
    ) rethrows -> (base: InventorySnapshot, head: InventorySnapshot) {
        let (baseScans, headScans) = LookedUpClassItems.removed(base: (baseScan, base), head: (headScan, head))
        var baseCandidates: [AssertionHelperID: AssertionHelperCandidate] = [:]
        var headCandidates: [AssertionHelperID: AssertionHelperCandidate] = [:]
        for scan in baseScans {
            baseCandidates.merge(scan.candidates()) { first, _ in first }
        }
        for scan in headScans {
            headCandidates.merge(scan.candidates()) { first, _ in first }
        }
        let agreed = Set(baseCandidates.keys).intersection(headCandidates.keys).filter { id in
            baseCandidates[id]?.hasRecognisedAssertion == true || headCandidates[id]?.hasRecognisedAssertion == true
        }
        func folded(_ candidates: [AssertionHelperID: AssertionHelperCandidate]) -> [AssertionHelperCandidate] {
            agreed.sorted().compactMap { candidates[$0] }
        }
        let baseFolded = folded(baseCandidates)
        let headFolded = folded(headCandidates)
        let suites = Dictionary((baseScans + headScans).map { ($0.module, $0.index.suitePaths) }) { $0.union($1) }
        let outsideNames = Dictionary(uniqueKeysWithValues: baseScans.map { ($0.module, $0.outsideNames) })
        let moves = TargetMove.all(base: baseScans.flatMap(\.tests), head: headScans.flatMap(\.tests))
        let around = moves.isEmpty ? (base: [:], head: [:]) : try surroundings(moves)
        func inventories(
            _ scans: [ModuleScan], folding folded: [AssertionHelperCandidate], in around: SurroundingsReader.ByTarget
        ) -> [ModuleInventory] {
            scans.map { scan in
                scan.inventory(
                    folding: folded, readingHelperCalls: true, suites: suites[scan.module] ?? [],
                    outsideNames: outsideNames[scan.module] ?? AssertionRecognizer.xctestFunctions,
                    surroundings: around[scan.module] ?? TargetSurroundings()
                )
            }
        }
        var baseSnapshot = snapshot(of: inventories(baseScans, folding: baseFolded, in: around.base))
        var headSnapshot = snapshot(of: inventories(headScans, folding: headFolded, in: around.head))
        baseSnapshot.unbuilt = UnbuiltTestScan.functions(
            in: baseScan, unbuilt: parsed(base.unbuilt, testModule: base.unbuiltModule), before: []
        )
        headSnapshot.unbuilt = UnbuiltTestScan.functions(
            in: headScan, unbuilt: parsed(head.unbuilt, testModule: head.unbuiltModule), before: baseScan.modules
        )
        MovedFileCheck.apply(base: baseSnapshot, baseFiles: base, head: &headSnapshot, headFiles: head)
        return (baseSnapshot, headSnapshot)
    }

    /// Each test module's files, each parsed once, in path order.
    private static func parsed(
        _ files: [SourceFile], testModule: (String) -> String?
    ) -> UnbuiltTestScan.ParsedModules {
        var filesByModule: UnbuiltTestScan.ParsedModules = [:]
        for file in files.sorted(by: { $0.path < $1.path }) {
            guard let module = testModule(file.path) else {
                continue
            }
            filesByModule[module, default: []].append((file.path, Parser.parse(source: file.contents)))
        }
        return filesByModule
    }

    /// The snapshot of the modules' inventories, in module order.
    private static func snapshot(of inventories: [ModuleInventory]) -> InventorySnapshot {
        var entries: [InventoryEntry] = []
        var undiscovered: [UndiscoveredFunction] = []
        var supportItems: [SupportItem] = []
        var imports: [String: [FileImport]] = [:]
        var assumedClassCount = 0
        var foldedHelperCount = 0
        for inventory in inventories {
            entries += inventory.entries
            undiscovered += inventory.undiscovered
            supportItems += inventory.supportItems
            imports.merge(inventory.imports) { first, _ in first }
            assumedClassCount += inventory.assumedClassCount
            foldedHelperCount += inventory.foldedHelperCount
        }
        var snapshot = InventorySnapshot(
            entries: IdentityResolver.resolveCollisions(entries),
            undiscovered: undiscovered.sorted { lhs, rhs in
                (lhs.key.description, lhs.file, lhs.bodyHash) < (rhs.key.description, rhs.file, rhs.bodyHash)
            },
            supportItems: supportItems.sorted { lhs, rhs in
                sortKey(lhs).lexicographicallyPrecedes(sortKey(rhs))
            },
            notes: [assumedClassNote(assumedClassCount), foldedHelperNote(foldedHelperCount)].compactMap(\.self)
        )
        snapshot.imports = imports
        return snapshot
    }

    /// E106: the snapshot note for the assertion helpers counted in their callers' bodies; `nil`
    /// for none. A count only, so no repository text reaches the header (NFR-14).
    static func foldedHelperNote(_ count: Int) -> String? {
        guard count > 0 else {
            return nil
        }
        return "assertion helpers counted in their calling tests' bodies: \(count) (E106)"
    }

    /// D21: the snapshot note for classes assumed to be XCTest classes; `nil` for none.
    static func assumedClassNote(_ count: Int) -> String? {
        guard count > 0 else {
            return nil
        }
        let noun = count == 1 ? "class" : "classes"
        return "assumed XCTestCase subclasses (superclass outside the target): \(count) \(noun) (D21)"
    }

    private static func sortKey(_ item: SupportItem) -> [String] {
        [item.module, item.file, item.suitePath.joined(separator: "."), item.kind.rawValue, item.text]
    }
}
