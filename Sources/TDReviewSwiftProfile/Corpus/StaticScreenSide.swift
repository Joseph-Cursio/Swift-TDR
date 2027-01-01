/// One revision's package facts in a ``StaticScreenResult``, read from committed objects only:
/// nothing is built and no manifest is run (D19, NFR-8).
public struct StaticScreenSide: Hashable, Sendable {
    /// The manifest files at the package root (`Package.swift`, `Package@swift-*.swift`), sorted.
    public var manifests: [String]
    /// The manifest SwiftPM would read for Swift 6.4 (``ManifestSelection``, E84); nil when the
    /// revision has no `Package.swift` (D23).
    public var selectedManifest: String?
    /// The selected manifest's `swift-tools-version` as SwiftPM reads it: `<major>.<minor>.<patch>`,
    /// `unmarked` (no specification) or `malformed`; nil without a manifest.
    public var toolsVersion: String?
    /// Whether `Package.resolved` is committed at the package root (EX-10).
    public var packageResolved: Bool
    /// Whether `.td-review.yml` is committed at the package root (CF-1). The screen never reads it.
    public var tdReviewConfig: Bool
    /// The test targets' names, sorted: the manifest's when its targets were read, else SwiftPM's
    /// convention (`Tests/<Name>/` holding a Swift file), as the classification uses them (D19).
    public var testTargets: [String]
    /// Whether the layout came from the manifest's targets rather than the convention fallback (D19).
    public var layoutStatic: Bool
    /// Whether SW-9's digest reads the manifest as static (E91: the layout's notion, so it agrees
    /// with ``layoutStatic``; false without a manifest).
    public var manifestStatic: Bool
    /// Whether the manifest names a property-test library (swift-property-based) anywhere (VA-9).
    public var propertyLibrary: Bool

    /// A side of the given values.
    public init(
        manifests: [String],
        selectedManifest: String?,
        toolsVersion: String?,
        packageResolved: Bool,
        tdReviewConfig: Bool,
        testTargets: [String],
        layoutStatic: Bool,
        manifestStatic: Bool,
        propertyLibrary: Bool
    ) {
        self.manifests = manifests
        self.selectedManifest = selectedManifest
        self.toolsVersion = toolsVersion
        self.packageResolved = packageResolved
        self.tdReviewConfig = tdReviewConfig
        self.testTargets = testTargets
        self.layoutStatic = layoutStatic
        self.manifestStatic = manifestStatic
        self.propertyLibrary = propertyLibrary
    }
}
