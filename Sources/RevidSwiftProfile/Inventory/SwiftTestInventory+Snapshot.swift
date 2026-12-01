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
        var filesByModule: [String: [(path: String, tree: SourceFileSyntax)]] = [:]
        for file in files.sorted(by: { $0.path < $1.path }) {
            guard let module = testModule(file.path) else {
                continue
            }
            filesByModule[module, default: []].append((file.path, Parser.parse(source: file.contents)))
        }
        var entries: [InventoryEntry] = []
        var undiscovered: [UndiscoveredFunction] = []
        var supportItems: [SupportItem] = []
        var assumedClassCount = 0
        for module in filesByModule.keys.sorted() {
            let inventory = ModuleInventory(module: module, files: filesByModule[module] ?? [])
            entries += inventory.entries
            undiscovered += inventory.undiscovered
            supportItems += inventory.supportItems
            assumedClassCount += inventory.assumedClassCount
        }
        return InventorySnapshot(
            entries: IdentityResolver.resolveCollisions(entries),
            undiscovered: undiscovered.sorted { lhs, rhs in
                (lhs.key.description, lhs.file, lhs.bodyHash) < (rhs.key.description, rhs.file, rhs.bodyHash)
            },
            supportItems: supportItems.sorted { lhs, rhs in
                sortKey(lhs).lexicographicallyPrecedes(sortKey(rhs))
            },
            notes: assumedClassNote(assumedClassCount).map { [$0] } ?? []
        )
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
