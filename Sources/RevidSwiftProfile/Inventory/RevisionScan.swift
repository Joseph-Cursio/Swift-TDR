import SwiftSyntax

/// One revision's test targets, each parsed and scanned once (E106, D21).
struct RevisionScan {
    let files: UnbuiltTestScan.ParsedModules
    /// In module order.
    private(set) var modules: [ModuleScan]

    init(files: UnbuiltTestScan.ParsedModules) {
        self.files = files
        modules = files.keys.sorted().map { ModuleScan(module: $0, files: files[$0] ?? []) }
    }

    func module(_ name: String) -> ModuleScan? {
        modules.first { $0.module == name }
    }

    /// D21: scans the modules in `names` again, with these superclasses as no test classes.
    mutating func setPlainSuperclasses(_ names: [String: Set<String>]) {
        modules = modules.map { scan in
            guard let plain = names[scan.module], !plain.isEmpty else {
                return scan
            }
            return ModuleScan(module: scan.module, files: files[scan.module] ?? [], plainSuperclasses: plain)
        }
    }
}
