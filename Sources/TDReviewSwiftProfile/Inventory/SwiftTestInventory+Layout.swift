import TDReviewCore

public extension SwiftTestInventory {
    /// The full static inventory of one revision, with test-target membership and module
    /// taken from `layout` (D19) instead of the `Tests/<Target>/` convention: a file is
    /// inventoried when ``SwiftPackageLayout/testModule(forSwiftFile:)`` names a module for
    /// it, and the files of one module are read together (D4, D21).
    static func snapshot(of files: [SourceFile], layout: SwiftPackageLayout) -> InventorySnapshot {
        snapshot(of: files, testModule: layout.testModule(forSwiftFile:))
    }

    /// E106: both revisions' inventories, each with test-target membership from its own layout
    /// (D19), with the assertion helpers both revisions agree on folded into their callers. It knows
    /// the test targets' files only; classification reads the rest of the package too, for superclasses
    /// (D21) and moved tests (D9): ``SwiftTestSources/snapshots(package:)``. ``snapshot(of:layout:)``
    /// (ID-1, `td-review inventory`) never folds.
    /// `unbuiltBase` and `unbuiltHead` are ``SwiftTestSources``' files of those names, D6's evidence only.
    static func snapshots(
        base: [SourceFile],
        baseLayout: SwiftPackageLayout,
        head: [SourceFile],
        headLayout: SwiftPackageLayout,
        unbuiltBase: [SourceFile] = [],
        unbuiltHead: [SourceFile] = []
    ) -> (base: InventorySnapshot, head: InventorySnapshot) {
        snapshots(
            base: RevisionFiles(built: base, unbuilt: unbuiltBase, layout: baseLayout),
            head: RevisionFiles(built: head, unbuilt: unbuiltHead, layout: headLayout)
        )
    }

    /// ``snapshots(base:baseLayout:head:headLayout:)`` under the `Tests/<Target>/` convention.
    static func snapshots(
        base: [SourceFile],
        head: [SourceFile]
    ) -> (base: InventorySnapshot, head: InventorySnapshot) {
        snapshots(base: base, baseLayout: .conventional, head: head, headLayout: .conventional)
    }
}
