/// What a static `Package.swift` declares that the layout needs (D19).
struct DeclaredManifest: Hashable, Sendable {
    /// The targets, in manifest order.
    var targets: [DeclaredTarget]
    /// Every target named in a product's `targets:`; empty when there is no `products:`
    /// argument (or it is empty), `nil` when it is not static or the manifest touches a
    /// package's `.products` member. A product makes its targets available outside the
    /// package, which counts as a non-test dependent for SW-10.
    var productTargets: Set<String>?
    /// Its `swift-tools-version` (E84), which decides whether a lone target takes a whole directory (D26).
    var toolsVersion: ManifestToolsVersion
}
