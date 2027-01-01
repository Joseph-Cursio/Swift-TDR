import Foundation
import TDReviewCore

/// The Swift profile's classification pipeline for one package between two commits
/// (§6.4, §7.2–7.3): changed paths with their IN-6 classes, both static inventories,
/// and one change class per test (CL-1).
///
/// Everything is read from committed objects, never the checkout (NFR-4, D17), and
/// nothing from the repository is executed: no build, no manifest evaluation (NFR-8).
public enum SwiftClassification {
    /// Classifies every test in the package at `packagePrefix` between `base` and `head`.
    ///
    /// Each side's layout comes from a syntactic read of the manifest SwiftPM would select at
    /// that side (``ManifestSelection``: SwiftPM's pick for Swift 6.4, an exact-key
    /// `Package@swift-6.4.0/6.4/6.swift`, else the highest `Package@swift-<version>.swift` when
    /// its tools version is above `Package.swift`'s, else `Package.swift`; D19, E84).
    /// A changed path is classified with the head layout unless it was
    /// deleted, then with the base layout. Both layouts' disclosures are appended to the
    /// result's (``layoutDisclosures(base:head:)``).
    ///
    /// - Parameters:
    ///   - repository: The repository holding both commits.
    ///   - base: Full SHA of the base commit.
    ///   - head: Full SHA of the head commit.
    ///   - packagePrefix: The package directory relative to the repository root; `""` for the root.
    ///   - declarations: `.td-review.yml`'s test-support targets and snapshot globs (CF-1, E59).
    ///   - supportScope: CL-2's support scope: `target` (default) or `callgraph` (SW-14, `narrowed`).
    /// - Returns: The classifier's result, with warnings appended for unresolved symbolic links
    ///   (D20), paths that are not UTF-8 (D22) and test sources that are not UTF-8.
    /// - Throws: ``MissingManifestError`` when neither commit has `Package.swift` at the
    ///   prefix (D23); ``GitError`` when git fails.
    public static func classify(
        repository: GitRepository,
        base: String,
        head: String,
        packagePrefix: String,
        declarations: ClassificationDeclarations = .empty,
        supportScope: SupportScope = .target
    ) throws -> ClassificationResult {
        try analyze(
            repository: repository, base: base, head: head, packagePrefix: packagePrefix, declarations: declarations,
            supportScope: supportScope
        ).result
    }

    /// ``classify(repository:base:head:packagePrefix:)``, keeping each side's inventory and test
    /// sources: running an arm needs them for failure sites (NO-3) and test selection. The
    /// inventories have the assertion helpers both revisions agree on folded into their callers
    /// (E106), unlike `td-review inventory`'s.
    public static func analyze(
        repository: GitRepository,
        base: String,
        head: String,
        packagePrefix: String,
        declarations: ClassificationDeclarations = .empty,
        supportScope: SupportScope = .target
    ) throws -> SwiftRevisionAnalysis {
        let prefix = ChangedPathDiff.normalisedPrefix(packagePrefix)
        let baseTree = try repository.tree(at: base, under: prefix)
        let headTree = try repository.tree(at: head, under: prefix)
        var packages = try packageSides(
            repository: repository, base: baseTree, head: headTree, packagePrefix: prefix, declarations: declarations
        )
        let (baseLayout, headLayout) = (packages.base.layout, packages.head.layout)

        // D20: a Swift file a target reaches by several paths has one here; the partitions hash them all.
        let linked = LinkedFilePair(
            base: LinkedFileSide(tree: baseTree, layout: baseLayout, packagePrefix: prefix),
            head: LinkedFileSide(tree: headTree, layout: headLayout, packagePrefix: prefix)
        )
        (packages.base.linkedNames, packages.head.linkedNames) = (linked.baseNames, linked.headNames)

        let undecodable = Set(baseTree.undecodablePaths + headTree.undecodablePaths)
        let paths = changedPaths(linked, undecodablePaths: undecodable, packagePrefix: prefix)
        let files = PackageSwiftFiles(repository: repository, linked: linked, undecodablePaths: undecodable)
        let sources = try SwiftTestSources.load(files)

        // E106: both inventories at once, so an assertion helper both revisions agree on is
        // folded into its callers at both; these are the snapshots every later step reads.
        let (baseSnapshot, headSnapshot) = try sources.snapshots(package: files)
        var result = try rows(
            base: baseSnapshot, head: headSnapshot, changedPaths: paths, supportScope: supportScope,
            declarations: packageDeclarations(files)
        )
        result.disclosures += layoutDisclosures(base: packages.base.disclosures, head: packages.head.disclosures)
        result.outsidePaths = codeFirst(try repository.changedPaths(base, head, outside: prefix))
        result.warnings += [ClassificationDisclosures.outsideWarning(result.outsidePaths)].compactMap(\.self)
        result.warnings += treeWarnings(base: baseTree, head: headTree, packagePrefix: prefix)
        result.warnings += sources.warnings
        return SwiftRevisionAnalysis(
            result: result,
            base: SwiftRevisionAnalysis.Side(
                snapshot: baseSnapshot, sources: sources.base, package: packages.base,
                partitions: partitions(baseTree, layout: baseLayout, packagePrefix: prefix)
            ),
            head: SwiftRevisionAnalysis.Side(
                snapshot: headSnapshot, sources: sources.head, package: packages.head,
                partitions: partitions(headTree, layout: headLayout, packagePrefix: prefix)
            )
        )
    }

    /// Swift files before others, so that a report that names a few doesn't name only documents and settings (E137).
    static func codeFirst(_ paths: [String]) -> [String] {
        paths.filter { $0.hasSuffix(".swift") } + paths.filter { !$0.hasSuffix(".swift") }
    }

    /// The changed paths between two revisions, a file that a target compiles by several paths listed once (D20).
    /// `undecodablePaths` are repository-relative.
    private static func changedPaths(
        _ linked: LinkedFilePair, undecodablePaths: Set<String>, packagePrefix prefix: String
    ) -> [ChangedPath] {
        changedPaths(
            base: linked.base.tree.blobs,
            head: linked.head.tree.blobs,
            packagePrefix: prefix,
            baseLayout: linked.base.layout,
            headLayout: linked.head.layout,
            undecodablePaths: Set(
                undecodablePaths.compactMap { ChangedPathDiff.packageRelativePath($0, prefix: prefix) }
            )
        )
        .filter { linked.lists($0.path) }
    }

    /// IN-2: a side's partition hashes over its package-relative `(path, blob SHA)` pairs, each
    /// path placed by the side's own layout (IN-6). D22's undecodable paths keep their escaped
    /// spelling and class `other`, so they key the production partition. A submodule's gitlink
    /// adds its `(path, commit SHA)` pair, placed by its path like a file: the arm's workspace
    /// builds the submodule at that commit (E13), so a pointer-only change must change a key (E68).
    static func partitions(
        _ tree: TreeListing, layout: SwiftPackageLayout, packagePrefix prefix: String
    ) -> PartitionHashes {
        var blobs: [String: String] = [:]
        for (path, sha) in tree.gitlinks {
            if let relative = ChangedPathDiff.packageRelativePath(path, prefix: prefix) {
                blobs[relative] = sha
            }
        }
        for (path, sha) in tree.blobs {
            if let relative = ChangedPathDiff.packageRelativePath(path, prefix: prefix) {
                blobs[relative] = sha
            }
        }
        let undecodable = Set(
            tree.undecodablePaths.compactMap { ChangedPathDiff.packageRelativePath($0, prefix: prefix) }
        )
        return PartitionHashes(blobs: blobs) { path in
            undecodable.contains(path) ? .other : layout.classify(path).pathClass
        }
    }

    /// D19: each side's layout, read from the manifest SwiftPM would select at that side for
    /// Swift 6.4 (``ManifestSelection``), with one `git cat-file --batch` call.
    ///
    /// - Throws: ``MissingManifestError`` when neither side has `Package.swift` (D23).
    static func layouts(
        repository: GitRepository,
        base: TreeListing,
        head: TreeListing,
        packagePrefix prefix: String
    ) throws -> (base: SwiftPackageLayout, head: SwiftPackageLayout) {
        let sides = try packageSides(repository: repository, base: base, head: head, packagePrefix: prefix)
        return (sides.base.layout, sides.head.layout)
    }

    /// D19: each side's selected manifest, its layout and its package-relative paths.
    static func packageSides(
        repository: GitRepository,
        base: TreeListing,
        head: TreeListing,
        packagePrefix prefix: String,
        declarations: ClassificationDeclarations = .empty
    ) throws -> (base: SwiftPackageSide, head: SwiftPackageSide) {
        func packagePaths(_ tree: TreeListing) -> [String] {
            tree.blobs.keys.compactMap { ChangedPathDiff.packageRelativePath($0, prefix: prefix) }
        }
        let basePaths = packagePaths(base)
        let headPaths = packagePaths(head)
        guard basePaths.contains("Package.swift") || headPaths.contains("Package.swift") else {
            throw MissingManifestError(packagePrefix: prefix)
        }
        func manifestSHA(_ name: String?, tree: TreeListing) -> String? {
            name.flatMap { tree.blobs[prefix.isEmpty ? $0 : "\(prefix)/\($0)"] }
        }
        // E84: each side's exact-key manifest, or `Package.swift` and the version-specific
        // candidate, in one call; the pick compares the latter two's tools versions.
        let candidates = ManifestSelection.manifestsToRead(among: basePaths).compactMap { manifestSHA($0, tree: base) }
            + ManifestSelection.manifestsToRead(among: headPaths).compactMap { manifestSHA($0, tree: head) }
        let manifests = try repository.contents(ofBlobs: candidates)
        func manifestText(_ sha: String?) -> String? {
            // A manifest that is not UTF-8 reads as empty text, which is not static (D19).
            sha.flatMap { manifests[$0] }.map { String(bytes: $0, encoding: .utf8) ?? "" }
        }
        let baseName = ManifestSelection.manifestName(among: basePaths) { manifestText(manifestSHA($0, tree: base)) }
        let headName = ManifestSelection.manifestName(among: headPaths) { manifestText(manifestSHA($0, tree: head)) }
        let baseSHA = manifestSHA(baseName, tree: base)
        let headSHA = manifestSHA(headName, tree: head)
        func side(_ sha: String?, name: String?, paths: [String], tree: TreeListing) -> SwiftPackageSide {
            let text = manifestText(sha)
            let manifestName = name ?? "Package.swift"
            return SwiftPackageSide(
                layout: SwiftPackageLayout.parse(
                    manifest: text,
                    paths: paths,
                    unlisted: unlistedPaths(tree, packagePrefix: prefix),
                    manifestName: manifestName,
                    declarations: declarations
                ),
                manifest: text,
                manifestName: manifestName,
                paths: paths
            )
        }
        return (
            side(baseSHA, name: baseName, paths: basePaths, tree: base),
            side(headSHA, name: headName, paths: headPaths, tree: head)
        )
    }

    /// D26: the package-relative entries of `tree` that are in no path TD-Review lists: submodules and the symbolic
    /// links it does not follow (D20). A link at the package's root that leads nowhere is no directory to SwiftPM, so
    /// it is left out.
    static func unlistedPaths(_ tree: TreeListing, packagePrefix prefix: String) -> [String] {
        func relative(_ paths: [String]) -> [String] {
            paths.compactMap { ChangedPathDiff.packageRelativePath($0, prefix: prefix) }
        }
        return relative(tree.gitlinks.keys.sorted()) + relative(tree.unresolvedSymlinks).filter { $0.contains("/") }
            + relative(tree.enclosingSymlinks)
    }

    /// IN-6: every path that differs between the two blob maps, with its class, module and
    /// dependent test modules, relative to the package root and sorted by path.
    ///
    /// D19: an added or modified path is classified with `headLayout`, a deleted one with
    /// `baseLayout`. D22: a path in `undecodablePaths` (package-relative) is `other`.
    public static func changedPaths(
        base: [String: String],
        head: [String: String],
        packagePrefix: String,
        baseLayout: SwiftPackageLayout = .conventional,
        headLayout: SwiftPackageLayout = .conventional,
        undecodablePaths: Set<String> = []
    ) -> [ChangedPath] {
        ChangedPathDiff.changes(base: base, head: head, packagePrefix: packagePrefix).map { change in
            guard !undecodablePaths.contains(change.path) else {
                return ChangedPath(path: change.path, change: change.change, pathClass: .other, module: nil)
            }
            let layout = change.change == .deleted ? baseLayout : headLayout
            let classified = layout.classify(change.path)
            return ChangedPath(
                path: change.path,
                change: change.change,
                pathClass: classified.pathClass,
                module: classified.module,
                dependentTestModules: classified.dependentTestModules
            )
        }
    }

    /// D19: both revisions' layout disclosures. A line both sides give is shown once, as is;
    /// a line only one side gives is prefixed `base: ` or `head: `. Shared lines come first in
    /// head order, then base-only lines, then head-only lines, each in their side's order.
    static func layoutDisclosures(base: [String], head: [String]) -> [String] {
        let shared = head.filter(base.contains)
        let baseOnly = base.filter { !head.contains($0) }.map { "base: " + $0 }
        let headOnly = head.filter { !base.contains($0) }.map { "head: " + $0 }
        var seen: Set<String> = []
        return (shared + baseOnly + headOnly).filter { seen.insert($0).inserted }
    }

    /// D20: one warning each for the links that could not be resolved and those to an enclosing directory.
    static func linkWarnings(unresolved: [String], within place: String, enclosing: [String]) -> [String] {
        var warnings: [String] = []
        if !unresolved.isEmpty {
            warnings.append(
                "\(unresolved.count) symbolic link(s) could not be resolved\(place) and were skipped (D20): "
                    + unresolved.joined(separator: ", ")
            )
        }
        if !enclosing.isEmpty {
            warnings.append(
                "\(enclosing.count) symbolic link(s) to an enclosing directory were not followed (D20): "
                    + enclosing.joined(separator: ", ")
            )
        }
        return warnings
    }

    /// D20 and D22: one warning each for symbolic links that could not be resolved, links to an
    /// enclosing directory (never followed), and paths that are not UTF-8, on either side,
    /// package-relative and sorted.
    static func treeWarnings(base: TreeListing, head: TreeListing, packagePrefix: String) -> [String] {
        func relative(_ paths: [String]) -> [String] {
            Set(paths.compactMap { ChangedPathDiff.packageRelativePath($0, prefix: packagePrefix) }).sorted()
        }
        var warnings = linkWarnings(
            unresolved: relative(base.unresolvedSymlinks + head.unresolvedSymlinks), within: " within the commit",
            enclosing: relative(base.enclosingSymlinks + head.enclosingSymlinks)
        )
        let undecodable = relative(base.undecodablePaths + head.undecodablePaths)
        if !undecodable.isEmpty {
            warnings.append(
                "\(undecodable.count) path(s) not valid UTF-8, shown with octal escapes, classed other "
                    + "and not inventoried (D22): " + undecodable.joined(separator: ", ")
            )
        }
        return warnings
    }
}
