/// One revision of the package as the hybrid arms need it (SW-8, SW-9): the manifest SwiftPM
/// selects, the layout read from it (D19) and every path, relative to the package root.
public struct SwiftPackageSide: Hashable, Sendable {
    public var layout: SwiftPackageLayout
    /// The selected manifest's text; `nil` when the revision has none.
    public var manifest: String?
    public var manifestName: String
    /// Sorted.
    public var paths: [String]
    /// D20: the names of the files a target reaches by several of ``paths``.
    var linkedNames: LinkedFileNames = .empty

    /// D20: ``paths`` with each Swift file of a test or test-support target once per target.
    var namedPaths: [String] { linkedNames.isEmpty ? paths : paths.filter(linkedNames.isName) }

    /// D19, D20: the side's header lines. A file that a literal `exclude:` takes out at one path and the target
    /// compiles at another is inventoried, so D25's line doesn't list it.
    var disclosures: [String] {
        guard !linkedNames.isEmpty else { return layout.disclosures }
        let all = layout.literalExclusions
        let excluded = all.filter(linkedNames.isName)
        let line = SwiftPackageLayout.literalExclusionsDisclosure(all, manifestName: manifestName)
        let kept = excluded.isEmpty
            ? [] : [SwiftPackageLayout.literalExclusionsDisclosure(excluded, manifestName: manifestName)]
        return layout.disclosures.flatMap { !all.isEmpty && $0 == line ? kept : [$0] } + [LinkedFileNames.disclosure]
    }

    public init(layout: SwiftPackageLayout, manifest: String?, manifestName: String, paths: [String]) {
        self.layout = layout
        self.manifest = manifest
        self.manifestName = manifestName
        self.paths = paths.sorted()
    }
}
