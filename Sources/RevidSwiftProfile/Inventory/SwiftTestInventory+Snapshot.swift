import RevidCore
import SwiftParser
import SwiftSyntax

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
        )
    }

    /// The same, with the superclasses the test targets don't declare looked up in the package's other targets where a
    /// row depends on them (D21, ``OutsideSuperclassScan``).
    static func snapshots(
        base: RevisionFiles, head: RevisionFiles, package: PackageSwiftFiles
    ) throws -> (base: InventorySnapshot, head: InventorySnapshot) {
        var baseScan = RevisionScan(files: parsed(base.built, testModule: base.testModule))
        var headScan = RevisionScan(files: parsed(head.built, testModule: head.testModule))
        try OutsideSuperclassScan.apply(base: &baseScan, head: &headScan, package: package)
        return snapshots(base: base, baseScan: baseScan, head: head, headScan: headScan)
    }

    private static func snapshots(
        base: RevisionFiles, baseScan: RevisionScan, head: RevisionFiles, headScan: RevisionScan
    ) -> (base: InventorySnapshot, head: InventorySnapshot) {
        let (baseScans, headScans) = (baseScan.modules, headScan.modules)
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
        func inventories(_ scans: [ModuleScan], folding folded: [AssertionHelperCandidate]) -> [ModuleInventory] {
            scans.map { $0.inventory(folding: folded, suites: suites[$0.module] ?? []) }
        }
        var baseSnapshot = snapshot(of: inventories(baseScans, folding: baseFolded))
        var headSnapshot = snapshot(of: inventories(headScans, folding: headFolded))
        baseSnapshot.unbuilt = UnbuiltTestScan.functions(
            in: baseScan, unbuilt: parsed(base.unbuilt, testModule: base.unbuiltModule), before: []
        )
        headSnapshot.unbuilt = UnbuiltTestScan.functions(
            in: headScan, unbuilt: parsed(head.unbuilt, testModule: head.unbuiltModule), before: baseScans
        )
        MovedFileCheck.apply(base: baseSnapshot, baseFiles: base, head: &headSnapshot, headFiles: head)
        (baseSnapshot.supportItems, headSnapshot.supportItems) = LookedUpClassItems.removed(
            base: .init(items: baseSnapshot.supportItems, scan: baseScan, files: base),
            head: .init(items: headSnapshot.supportItems, scan: headScan, files: head)
        )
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
        var assumedClassCount = 0
        var foldedHelperCount = 0
        for inventory in inventories {
            entries += inventory.entries
            undiscovered += inventory.undiscovered
            supportItems += inventory.supportItems
            assumedClassCount += inventory.assumedClassCount
            foldedHelperCount += inventory.foldedHelperCount
        }
        return InventorySnapshot(
            entries: IdentityResolver.resolveCollisions(entries),
            undiscovered: undiscovered.sorted { lhs, rhs in
                (lhs.key.description, lhs.file, lhs.bodyHash) < (rhs.key.description, rhs.file, rhs.bodyHash)
            },
            supportItems: supportItems.sorted { lhs, rhs in
                sortKey(lhs).lexicographicallyPrecedes(sortKey(rhs))
            },
            notes: [assumedClassNote(assumedClassCount), foldedHelperNote(foldedHelperCount)].compactMap(\.self)
        )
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
