import RevidCore
import SwiftSyntax

/// D6: the functions the runner lost with their class or their file, for ``InventorySnapshot/unbuilt``.
///
/// A class that was an XCTest class at base and is not one at head still declares its tests, and so does
/// a file the manifest excludes. The target's own scan sees neither, so the target is scanned again as if
/// the class were still one and the file still built, and what those declare is returned: the tests and the
/// undiscovered functions, so one that was undiscovered at base too cancels. Only both revisions together
/// tell which class lost its superclass; any other type with a `test*` method says nothing. A target with
/// no such class or file is not scanned again.
enum UnbuiltTestScan {
    /// Each test module's parsed files, in path order.
    typealias ParsedModules = [String: [(path: String, tree: SourceFileSyntax)]]

    /// `built` and `scans` are one revision's targets, `unbuilt` the files each does not build, and
    /// `before` the base's scans when the revision is head. Sorted (NFR-1).
    static func functions(
        built: ParsedModules, scans: [ModuleScan], unbuilt: ParsedModules, before: [ModuleScan]
    ) -> [UndiscoveredFunction] {
        let indexes = Dictionary(uniqueKeysWithValues: scans.map { ($0.module, $0.index) })
        let formerClasses = Dictionary(uniqueKeysWithValues: before.map { ($0.module, $0.index.xctestClasses) })
        var found: [UndiscoveredFunction] = []
        for module in Set(built.keys).union(unbuilt.keys).sorted() {
            let added = unbuilt[module] ?? []
            let index = indexes[module]
            // A Swift Testing suite already lists its functions without `@Test`.
            let lost = (formerClasses[module] ?? []).filter { path in
                index?.xctestClasses.contains(path) != true && index?.testContextPaths.contains(path) != true
            }
            guard !added.isEmpty || lost.contains(where: { index?.declarations[$0] != nil }) else {
                continue
            }
            let files = ((built[module] ?? []) + added).sorted { $0.path < $1.path }
            let inventory = ModuleScan(module: module, files: files, formerXCTestClasses: lost).inventory()
            let tests = inventory.entries.map { entry in
                UndiscoveredFunction(
                    key: entry.key, file: entry.file, bodyHash: entry.bodyHash, isEmptyBody: entry.isEmptyBody
                )
            }
            let paths = Set(added.map(\.path))
            found += (tests + inventory.undiscovered).filter { function in
                paths.contains(function.file) || lost.contains(ModuleTypeIndex.key(function.key.suitePath))
            }
        }
        return found.sorted { lhs, rhs in
            (lhs.key.description, lhs.file, lhs.bodyHash) < (rhs.key.description, rhs.file, rhs.bodyHash)
        }
    }
}
