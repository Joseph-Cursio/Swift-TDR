import SwiftSyntax

/// One revision's test targets, each parsed and scanned once (E106, D21).
struct RevisionScan {
    let files: UnbuiltTestScan.ParsedModules
    /// In module order.
    private(set) var modules: [ModuleScan]
    /// D21: per module, the classes that the lookup found to be no test classes.
    private(set) var lookedUpClasses: [String: Set<String>] = [:]

    init(files: UnbuiltTestScan.ParsedModules) {
        self.files = files
        modules = files.keys.sorted().map { ModuleScan(module: $0, files: files[$0] ?? []) }
    }

    func module(_ name: String) -> ModuleScan? {
        modules.first { $0.module == name }
    }

    /// D21: scans the modules in `names` again, with these superclasses as no test classes.
    mutating func setPlainSuperclasses(_ names: [String: Set<String>]) {
        for (offset, scan) in modules.enumerated() {
            guard let plain = names[scan.module], !plain.isEmpty else { continue }
            let read = ModuleScan(module: scan.module, files: files[scan.module] ?? [], plainSuperclasses: plain)
            lookedUpClasses[scan.module] = scan.index.xctestClasses.subtracting(read.index.xctestClasses)
            modules[offset] = read
        }
    }
}
