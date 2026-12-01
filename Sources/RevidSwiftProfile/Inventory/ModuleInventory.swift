import RevidCore
import SwiftSyntax

/// The inventory of one test target: a module-wide pre-pass (``ModuleTypeIndex``), then
/// one declaration walk per file, then the inherited XCTest identities (D4, D6, D9, D21,
/// SW-7, SW-12), then each test's context members and hash over the whole target's support
/// declarations (SW-14, ``TestContextBuilder``). Collisions are not resolved here (ID-3 is
/// applied to the whole snapshot).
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
        var declared: [InventoryEntry] = []
        var references: [ContextReferences] = []
        var declarations: [ContextDeclaration] = []
        for file in files {
            let visitor = TestDeclarationVisitor(module: module, file: file.path, tree: file.tree, index: index)
            visitor.walk(file.tree)
            declared += visitor.entries
            references += visitor.entryReferences
            undiscovered += visitor.undiscovered
            supportItems += visitor.supportItems
            declarations += visitor.contextDeclarations
            records += visitor.xctestMethods
        }
        let context = TestContextBuilder(declarations: declarations, index: index)
        entries = zip(declared, references).map { context.applying(to: $0, references: $1) }
        let inherited = InheritedXCTestEntries.entries(module: module, index: index, records: records)
        entries += inherited.map { entry, function in
            context.applying(to: entry, references: ContextReferenceVisitor.references(of: function))
        }
        assumedClassCount = index.assumedClassCount
    }
}
