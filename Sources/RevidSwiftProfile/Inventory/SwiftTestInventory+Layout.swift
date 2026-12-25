import RevidCore

public extension SwiftTestInventory {
    /// The full static inventory of one revision, with test-target membership and module
    /// taken from `layout` (D19) instead of the `Tests/<Target>/` convention: a file is
    /// inventoried when ``SwiftPackageLayout/testModule(forSwiftFile:)`` names a module for
    /// it, and the files of one module are read together (D4, D21).
    static func snapshot(of files: [SourceFile], layout: SwiftPackageLayout) -> InventorySnapshot {
        snapshot(of: files, testModule: layout.testModule(forSwiftFile:))
    }

    /// E106: both revisions' inventories, each with test-target membership from its own layout
    /// (D19), with the assertion helpers both revisions agree on folded into their callers. This is
    /// what classification reads; ``snapshot(of:layout:)`` (ID-1, `revid inventory`) never folds.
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
            base: RevisionFiles(base, unbuilt: unbuiltBase, layout: baseLayout),
            head: RevisionFiles(head, unbuilt: unbuiltHead, layout: headLayout)
        ) { _ in ([:], [:]) }
    }

    /// ``snapshots(base:baseLayout:head:headLayout:)`` under the `Tests/<Target>/` convention.
    static func snapshots(
        base: [SourceFile],
        head: [SourceFile]
    ) -> (base: InventorySnapshot, head: InventorySnapshot) {
        snapshots(base: base, baseLayout: .conventional, head: head, headLayout: .conventional)
    }
    /// The same for classification, with what is `around` the targets that a test moved between (D9, #48).
    internal static func snapshots(
        of sources: SwiftTestSources, around: SurroundingsReader
    ) throws -> (base: InventorySnapshot, head: InventorySnapshot) {
        try snapshots(
            base: RevisionFiles(sources.base, unbuilt: sources.unbuiltBase, layout: around.base.layout),
            head: RevisionFiles(sources.head, unbuilt: sources.unbuiltHead, layout: around.head.layout),
            surroundings: around.read
        )
    }
}
