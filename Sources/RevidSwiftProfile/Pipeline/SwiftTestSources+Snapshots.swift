import RevidCore

extension SwiftTestSources {
    /// Both revisions' inventories (``SwiftTestInventory/snapshots(base:head:package:)``). `package`
    /// lists a revision's Swift files and is called only when a superclass is looked up in them (D21).
    func snapshots(
        _ baseLayout: SwiftPackageLayout,
        _ headLayout: SwiftPackageLayout,
        package: (Revision) -> RevisionSwiftFiles
    ) throws -> (base: InventorySnapshot, head: InventorySnapshot) {
        try SwiftTestInventory.snapshots(
            base: RevisionFiles(built: base, unbuilt: unbuiltBase, layout: baseLayout, formerModules: formerModules),
            head: RevisionFiles(built: head, unbuilt: unbuiltHead, layout: headLayout, formerModules: formerModules),
            package: package
        )
    }
}
