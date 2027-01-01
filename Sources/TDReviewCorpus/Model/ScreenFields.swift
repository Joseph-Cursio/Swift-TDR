import TDReviewSwiftProfile

/// The static screen's values for a screened pull request, written flat into its
/// `screen.json` entry. Read from committed objects only, with no `.td-review.yml` declarations; no
/// manifest is run (D19, NFR-8).
public struct ScreenFields: Codable, Hashable, Sendable {
    /// Manifest files at the base's package root, sorted.
    public var manifestsBase: [String]
    /// Manifest files at the head's package root, sorted.
    public var manifestsHead: [String]
    /// The manifest SwiftPM would read at the base, when it has one.
    public var manifestSelectedBase: String?
    /// The manifest SwiftPM would read at the head, when it has one.
    public var manifestSelectedHead: String?
    /// The base's selected manifest's tools version (`6.0.0`, `unmarked` or `malformed`).
    public var toolsVersionBase: String?
    /// The head's selected manifest's tools version.
    public var toolsVersionHead: String?
    /// Whether the base commits `Package.resolved`.
    public var packageResolvedBase: Bool
    /// Whether the head commits `Package.resolved`.
    public var packageResolvedHead: Bool
    /// Whether the base commits `.td-review.yml` (never read: every PR is screened alike).
    public var revidYmlBase: Bool
    /// Whether the head commits `.td-review.yml`.
    public var revidYmlHead: Bool
    /// Test targets at the base.
    public var testTargetsBase: Int
    /// Test targets at the head.
    public var testTargetsHead: Int
    /// Whether the base's layout came from its manifest (false: SwiftPM convention fallback).
    public var layoutStaticBase: Bool
    /// Whether the head's layout came from its manifest.
    public var layoutStaticHead: Bool
    /// Whether SW-9's digest reads the base manifest as static (E91).
    public var manifestStaticBase: Bool
    /// Whether SW-9's digest reads the head manifest as static.
    public var manifestStaticHead: Bool
    /// Rows per change class, zero counts left out.
    public var classes: [String: Int]
    /// Rows flagged `randomised-inputs`, any class (the package's property tests; a prevalence count).
    public var randomisedRows: Int
    /// VA-9 (a): rows flagged `randomised-inputs` the pull request adds or modifies.
    public var randomisedChangedRows: Int
    /// Whether the base manifest names a property-test library.
    public var propertyLibraryBase: Bool
    /// Whether the head manifest names a property-test library.
    public var propertyLibraryHead: Bool
    /// VA-9 (d): test targets gaining the repository's first property-test library, sorted.
    public var propertyLibraryNewTargets: [String]
    /// VA-9 (e): the Swift files at the landed head that declare `@_cdecl("LLVMFuzzerTestOneInput")`,
    /// nested packages included (``FuzzTargetScan``), spelled per D22 and sorted; `nil` in a screen
    /// written before the scan.
    public var fuzzTargetFilesHead: [String]?
    /// Changed paths per IN-6 class, zero counts left out.
    public var changedPaths: [String: Int]
    /// SW-9: whether a test or test-support target's declaration differs.
    public var testDeclarationDiff: StaticComparison
    /// SW-9: whether an inherited package-level field differs.
    public var inheritedFieldDiff: StaticComparison
    /// SW-9's package-level reasons, verbatim.
    public var manifestPackageLevel: [String]
    /// SW-9's per-target gates with their reason.
    public var gatedTargets: [String: String]
    /// The pull request's strata (``ScreenStrata``), sorted.
    public var strata: [String]

    /// The fields of `result`.
    public init(_ result: StaticScreenResult) {
        manifestsBase = result.base.manifests
        manifestsHead = result.head.manifests
        manifestSelectedBase = result.base.selectedManifest
        manifestSelectedHead = result.head.selectedManifest
        toolsVersionBase = result.base.toolsVersion
        toolsVersionHead = result.head.toolsVersion
        packageResolvedBase = result.base.packageResolved
        packageResolvedHead = result.head.packageResolved
        revidYmlBase = result.base.tdReviewConfig
        revidYmlHead = result.head.tdReviewConfig
        testTargetsBase = result.base.testTargets.count
        testTargetsHead = result.head.testTargets.count
        layoutStaticBase = result.base.layoutStatic
        layoutStaticHead = result.head.layoutStatic
        manifestStaticBase = result.base.manifestStatic
        manifestStaticHead = result.head.manifestStatic
        classes = result.classCounts
        randomisedRows = result.randomisedRows
        randomisedChangedRows = result.randomisedChangedRows
        propertyLibraryBase = result.base.propertyLibrary
        propertyLibraryHead = result.head.propertyLibrary
        propertyLibraryNewTargets = result.firstPropertyLibraryTargets
        changedPaths = result.changedPaths
        testDeclarationDiff = result.testDeclarationDiff
        inheritedFieldDiff = result.inheritedFieldDiff
        manifestPackageLevel = result.manifestPackageLevel
        gatedTargets = result.gatedTargets
        strata = ScreenStrata.strata(of: result)
    }
}
