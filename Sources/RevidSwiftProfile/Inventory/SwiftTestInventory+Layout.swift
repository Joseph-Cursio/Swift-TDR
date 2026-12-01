import RevidCore

public extension SwiftTestInventory {
    /// The full static inventory of one revision, with test-target membership and module
    /// taken from `layout` (D19) instead of the `Tests/<Target>/` convention: a file is
    /// inventoried when ``SwiftPackageLayout/testModule(forSwiftFile:)`` names a module for
    /// it, and the files of one module are read together (D4, D21).
    static func snapshot(of files: [SourceFile], layout: SwiftPackageLayout) -> InventorySnapshot {
        snapshot(of: files, testModule: layout.testModule(forSwiftFile:))
    }
}
