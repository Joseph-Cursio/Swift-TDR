/// One revision of the package as the hybrid arms need it (SW-8, SW-9): the manifest SwiftPM
/// selects, the layout read from it (D19) and every path, relative to the package root.
public struct SwiftPackageSide: Hashable, Sendable {
    public var layout: SwiftPackageLayout
    /// The selected manifest's text; `nil` when the revision has none.
    public var manifest: String?
    public var manifestName: String
    /// Sorted.
    public var paths: [String]

    public init(layout: SwiftPackageLayout, manifest: String?, manifestName: String, paths: [String]) {
        self.layout = layout
        self.manifest = manifest
        self.manifestName = manifestName
        self.paths = paths.sorted()
    }
}
