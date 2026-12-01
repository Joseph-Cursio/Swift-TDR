import RevidCore
import SwiftSyntax

/// The inventory of one test target: a module-wide pre-pass (``ModuleTypeIndex``), then
/// one declaration walk per file, then the inherited XCTest identities (D4, D6, D9, D21,
/// SW-7, SW-12). Collisions are not resolved here (ID-3 is applied to the whole snapshot).
struct ModuleInventory {
    var entries: [InventoryEntry] = []
    var undiscovered: [UndiscoveredFunction] = []
    var supportItems: [SupportItem] = []
    /// D21: XCTest classes accepted only by the superclass-outside-the-target assumption.
    var assumedClassCount = 0

    /// `files` are the target's parsed files, in path order.
    init(module: String, files: [(path: String, tree: SourceFileSyntax)]) {
        let index = ModuleTypeIndexer.index(files)
        var records: [XCTestMethodRecord] = []
        for file in files {
            let visitor = TestDeclarationVisitor(module: module, file: file.path, tree: file.tree, index: index)
            visitor.walk(file.tree)
            entries += visitor.entries
            undiscovered += visitor.undiscovered
            supportItems += visitor.supportItems
            records += visitor.xctestMethods
        }
        entries += InheritedXCTestEntries.entries(module: module, index: index, records: records)
        assumedClassCount = index.assumedClassCount
    }
}
