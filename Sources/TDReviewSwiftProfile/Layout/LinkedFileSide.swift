import TDReviewCore

/// D20: one revision's committed files and where its layout places them, as ``LinkedFileNames`` reads them.
struct LinkedFileSide {
    /// A target's file: the target, and the file's repository-relative path with every directory link followed.
    private struct File: Hashable {
        var module: String
        var location: String
    }

    /// The paths, relative to the package root, by which a target reaches one file.
    private struct Paths {
        /// The paths at which the target compiles it.
        var compiled: [String] = []
        /// Those at which it is excluded or a resource.
        var others: [String] = []
        /// The path without a link, when the target holds the file there.
        var real: String?
    }

    let tree: TreeListing
    let layout: SwiftPackageLayout
    /// Normalised (``ChangedPathDiff/normalisedPrefix(_:)``).
    let packagePrefix: String

    /// The blob at `path`, relative to the package root.
    func sha(of path: String) -> String? {
        tree.blobs[packagePrefix.isEmpty ? path : "\(packagePrefix)/\(path)"]
    }

    /// The tree's blobs without the package's paths that `isIncluded` turns down.
    func blobs(where isIncluded: (String) -> Bool) -> [String: String] {
        tree.blobs.filter { path, _ in
            ChangedPathDiff.packageRelativePath(path, prefix: packagePrefix).map(isIncluded) ?? true
        }
    }

    /// Whether a test or test-support target compiles the file at `path`, relative to the package root.
    func compiles(_ path: String) -> Bool {
        sha(of: path) != nil && [.test, .testSupport].contains(layout.classify(path).pathClass)
    }

    /// Every other path of the files a target reaches by several → the file's name, taken from the paths
    /// `isPreferred` picks where it picks any.
    func names(preferring isPreferred: (String) -> Bool) -> [String: String] {
        var names: [String: String] = [:]
        for paths in linkedFiles() {
            let preferred = paths.compiled.filter(isPreferred)
            let candidates = preferred.isEmpty ? paths.compiled : preferred
            guard let name = candidates.first(where: { $0 == paths.real }) ?? candidates.min() else {
                continue
            }
            for path in paths.compiled + paths.others where path != name {
                names[path] = name
            }
        }
        return names
    }

    /// The paths of each Swift file that a target reaches through a directory link.
    private func linkedFiles() -> [Paths] {
        let real = Set(tree.linkedPaths.values).filter { tree.blobs[$0] != nil }.map { ($0, $0) }
        var files: [File: Paths] = [:]
        for (path, location) in tree.linkedPaths.map({ ($0.key, $0.value) }) + real where path.hasSuffix(".swift") {
            guard let relative = ChangedPathDiff.packageRelativePath(path, prefix: packagePrefix) else {
                continue
            }
            let place = layout.classify(relative)
            guard let module = place.module else {
                continue
            }
            var paths = files[File(module: module, location: location)] ?? Paths()
            if place.pathClass == .resourceOrSnapshot {
                paths.others.append(relative)
            } else {
                paths.compiled.append(relative)
            }
            if path == location {
                paths.real = relative
            }
            files[File(module: module, location: location)] = paths
        }
        return Array(files.values)
    }
}
