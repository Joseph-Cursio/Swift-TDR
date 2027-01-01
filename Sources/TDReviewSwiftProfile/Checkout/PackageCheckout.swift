import Foundation
import TDReviewCore

/// A package directory on disk with its targets read from the manifest, as classification reads a commit's: the
/// manifest SwiftPM selects (E84), parsed and never run (D19, NFR-8), the convention where it is not static (D25), and
/// a lone target's whole directory (D26). For `td-review inventory` (ID-1).
///
/// A directory without `Package.swift` is read by the `Tests/<Target>/` convention.
public struct PackageCheckout {
    /// How the targets were found, one line each (D19), in a fixed order.
    public var disclosures: [String] { side.disclosures }
    /// What was left out: links that are not followed (D20) and test files that are not UTF-8.
    public let warnings: [String]

    private let side: SwiftPackageSide
    private let sources: [SourceFile]

    /// Lists the package at `root` and reads its manifest and test files.
    ///
    /// - Throws: When `root` has neither `Package.swift` nor a `Tests/` directory, or when it, a directory that a test
    ///   target may use, or a test file can't be read.
    public init(at root: URL) throws {
        let entries = try FileManager.default.contentsOfDirectory(atPath: root.path)
        func text(_ name: String) -> String {
            // As at a commit: a manifest that is not UTF-8 reads as empty text, which is not static (D19).
            let data = try? Data(contentsOf: root.appendingPathComponent(name))
            return data.flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
        }
        let name = ManifestSelection.manifestName(among: entries, text: text)
        let manifest = name.map(text)
        let walk = try CheckoutWalk(root: root, wanted: Self.targetDirectories(of: manifest))
        guard manifest != nil || walk.directories.contains("Tests") else {
            throw UnreadablePackageError()
        }

        let tree = walk.tree
        let paths = tree.blobs.keys.sorted()
        // SwiftPM sees an empty folder too, and finds a target's root by it (D26).
        let unlisted = SwiftClassification.unlistedPaths(tree, packagePrefix: "") + walk.directories.sorted()
        let layout = SwiftPackageLayout.parse(
            manifest: manifest, paths: paths, unlisted: unlisted, manifestName: name ?? "Package.swift"
        )
        // SwiftPM fails on such a directory too, unless no target uses it.
        for (path, error) in walk.unreadable.sorted(by: { $0.key < $1.key }) where layout.canHoldTests(path) {
            throw error
        }
        var package = SwiftPackageSide(
            layout: layout, manifest: manifest, manifestName: name ?? "Package.swift", paths: paths
        )
        let linked = LinkedFileSide(tree: tree, layout: layout, packagePrefix: "")
        package.linkedNames = LinkedFileNames.names(base: linked, head: linked).head
        side = package
        let read = try Self.testSources(of: package, in: tree)
        sources = read.files
        warnings = SwiftClassification.linkWarnings(
            unresolved: tree.unresolvedSymlinks, within: "", enclosing: tree.enclosingSymlinks
        ) + read.warnings
    }

    /// The static inventory of the test targets (ID-1). No assertion helper is folded (E106).
    public func snapshot() -> InventorySnapshot {
        SwiftTestInventory.snapshot(of: sources, layout: side.layout)
    }

    /// The Swift files the test targets compile, each once per target (D20), by path, with a warning for each that is
    /// not UTF-8, as classification has it.
    private static func testSources(
        of package: SwiftPackageSide, in tree: TreeListing
    ) throws -> (files: [SourceFile], warnings: [String]) {
        var files: [SourceFile] = []
        var skipped: [String] = []
        for path in package.namedPaths where package.layout.testModule(forSwiftFile: path) != nil {
            guard let location = tree.blobs[path] else { continue }
            let data = try Data(contentsOf: URL(fileURLWithPath: location))
            if let text = String(bytes: data, encoding: .utf8) {
                files.append(SourceFile(path: path, contents: text))
            } else {
                skipped.append("skipped \(path): not valid UTF-8, so its tests are not inventoried")
            }
        }
        return (files, skipped)
    }

    /// Where a target's files can be: SwiftPM's predefined directories and every `path:` of a static manifest. Under
    /// any other, no file outside the predefined directories is a target's (D19, D25).
    private static func targetDirectories(of manifest: String?) -> [String] {
        let declared = manifest.flatMap(ManifestReader.read)?.targets.compactMap(\.path) ?? []
        return ["Tests"] + LayoutBuilder.sourceDirectories + LayoutBuilder.pluginDirectories
            + declared.map(LayoutBuilder.normalisedPath)
    }
}
