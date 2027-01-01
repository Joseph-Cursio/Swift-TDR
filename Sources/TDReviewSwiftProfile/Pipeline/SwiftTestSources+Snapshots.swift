import TDReviewCore

extension SwiftTestSources {
    /// Both revisions' inventories (``SwiftTestInventory/snapshots(base:head:package:)``). `package` reads other
    /// files only when a superclass (D21) or a moved test's surroundings (D9) may depend on them.
    func snapshots(package: PackageSwiftFiles) throws -> (base: InventorySnapshot, head: InventorySnapshot) {
        try SwiftTestInventory.snapshots(
            base: RevisionFiles(
                built: base, unbuilt: unbuiltBase, layout: package.base.layout, formerModules: formerModules
            ),
            head: RevisionFiles(
                built: head, unbuilt: unbuiltHead, layout: package.head.layout, formerModules: formerModules
            ),
            package: package
        )
    }
}
