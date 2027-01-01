import TDReviewSwiftProfile

/// A hand-built ``StaticScreenResult`` for the model and strata tests.
enum StaticScreenFixture {
    static func side(testTargets: [String]) -> StaticScreenSide {
        StaticScreenSide(
            manifests: ["Package.swift"],
            selectedManifest: "Package.swift",
            toolsVersion: "6.0.0",
            packageResolved: false,
            tdReviewConfig: false,
            testTargets: testTargets,
            layoutStatic: true,
            manifestStatic: true,
            propertyLibrary: false
        )
    }

    /// Base without test targets, head with `LibTests` (added): two new rows, one test path.
    static func result() -> StaticScreenResult {
        StaticScreenResult(
            base: side(testTargets: []),
            head: side(testTargets: ["LibTests"]),
            classCounts: ["new": 2],
            randomisedRows: 0,
            randomisedChangedRows: 0,
            changedPaths: ["test": 1],
            manifestPackageLevel: [],
            gatedTargets: ["LibTests": "target-missing"],
            testDeclarationDiff: .notCompared,
            inheritedFieldDiff: .same,
            firstPropertyLibraryTargets: []
        )
    }
}
