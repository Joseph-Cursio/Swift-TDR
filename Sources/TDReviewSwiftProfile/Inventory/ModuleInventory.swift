import SwiftSyntax
import TDReviewCore

/// The inventory of one test target: a module-wide pre-pass (``ModuleTypeIndex``), then
/// one declaration walk per file, then the inherited XCTest identities (D4, D6, D9, D21,
/// SW-7, SW-12), then each test's context members and hash over the whole target's support
/// declarations (SW-14, ``TestContextBuilder``). Collisions are not resolved here (ID-3 is
/// applied to the whole snapshot). Built by ``ModuleScan``, which classification also uses to
/// fold assertion helpers (E106).
struct ModuleInventory {
    var entries: [InventoryEntry] = []
    var undiscovered: [UndiscoveredFunction] = []
    var supportItems: [SupportItem] = []
    /// E146: what each of its files imports.
    var imports: [String: [FileImport]] = [:]
    /// D21: XCTest classes accepted only by the superclass-outside-the-target assumption.
    var assumedClassCount = 0
    /// E106: the assertion helpers counted in their callers' bodies (0 for ID-1's inventory).
    var foldedHelperCount = 0

    init() {
        // Filled by ``ModuleScan/inventory(folding:)``.
    }

    /// ID-1's inventory of the target; `files` are its parsed files, in path order.
    init(module: String, files: [(path: String, tree: SourceFileSyntax)]) {
        self = ModuleScan(module: module, files: files).inventory()
    }
}
