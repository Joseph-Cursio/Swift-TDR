import TDReviewCore

extension SwiftClassification {
    /// Classifies the tests of two inventories; `declarations` tell a renamed helper from another function (D12).
    static func rows(
        base: InventorySnapshot,
        head: InventorySnapshot,
        changedPaths: [ChangedPath],
        supportScope: SupportScope,
        declarations: PackageDeclarations
    ) throws -> ClassificationResult {
        let result = ChangeClassifier(comparator: SwiftBodyComparator(declarations: declarations)).classify(
            base: base, head: head, changedPaths: changedPaths, supportScope: supportScope
        )
        try declarations.checkLoaded()
        return result
    }

    /// D12: what `package` declares at both revisions, in the Swift files the layout places in its targets. They
    /// are read only when a test's local calls another function than it did. A production text counts once, so that a
    /// link that appears beside a helper doesn't declare it again (D20).
    static func packageDeclarations(_ package: PackageSwiftFiles) -> PackageDeclarations {
        let read = { @Sendable (revision: Revision) throws -> [PackageDeclarations.File] in
            let files = package.files(revision)
            let production = try files.sources { $0.place.pathClass == .production }
            let testCode = try files.sources { [.test, .testSupport].contains($0.place.pathClass) }
            var seen: Set<String> = []
            return production.filter { seen.insert($0.contents).inserted }
                .map { PackageDeclarations.File(source: $0, isTestCode: false) }
                + testCode.map { PackageDeclarations.File(source: $0, isTestCode: true) }
        }
        return PackageDeclarations { (try read(.base), try read(.head)) }
    }
}
