import Foundation
import TDReviewCore

/// SW-8: applies an ``OverlayPlan`` to a workspace. Files are written by `git checkout-index`
/// with fresh modification times: the incremental build compares times only, so a file that
/// kept an old time would not be recompiled (M0 finding).
enum HybridOverlay {
    /// Swaps the test revision's files in. The caller has checked that no gitlink sits under
    /// the swapped paths at either revision (EX-3).
    static func apply(
        _ plan: OverlayPlan,
        workspace: SwiftWorkspace,
        packagePrefix: String,
        repository: GitRepository,
        testCommit: String
    ) throws {
        let packageRoot = workspace.packageRoot
        let swapped = collapseLinks(plan.swapRoots + plan.loosePaths, packageRoot: packageRoot)
        remove(swapped, packageRoot: packageRoot)
        let prefix = packagePrefix.isEmpty ? "" : packagePrefix + "/"
        _ = try repository.export(testCommit, to: workspace.workspaceRoot, paths: swapped.map { prefix + $0 })
        for file in plan.emptiedFiles where !isReachedThroughLink(file, packageRoot: packageRoot) {
            truncate(FilePath.join(packageRoot, file))
        }
        for directory in plan.requiredDirectories {
            try? FileManager.default.createDirectory(
                atPath: FilePath.join(packageRoot, directory), withIntermediateDirectories: true
            )
        }
    }

    /// The paths to delete and write for a swap: a path reached through a symbolic link is
    /// replaced by the link (deleting through it would delete the link's target, which the
    /// tree lists elsewhere); paths under another path in the list are dropped. Sorted.
    static func collapseLinks(_ paths: [String], packageRoot: String) -> [String] {
        let collapsed = Set(paths.map { path in
            let parts = path.split(separator: "/").map(String.init)
            for length in 1..<max(parts.count, 1) {
                let ancestor = parts.prefix(length).joined(separator: "/")
                if isLink(FilePath.join(packageRoot, ancestor)) {
                    return ancestor
                }
            }
            return path
        })
        return collapsed.filter { path in !collapsed.contains { path.hasPrefix($0 + "/") } }.sorted()
    }

    /// Whether a directory above `path` (package-relative) is a symbolic link in the workspace.
    static func isReachedThroughLink(_ path: String, packageRoot: String) -> Bool {
        collapseLinks([path], packageRoot: packageRoot) != [path]
    }

    static func remove(_ paths: [String], packageRoot: String) {
        for path in paths {
            try? FileManager.default.removeItem(atPath: FilePath.join(packageRoot, path))
        }
    }

    private static func isLink(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeSymbolicLink
    }

    /// Empties every `.swift` file under `directory`: the files stay, so an explicit
    /// `sources:` list stays valid (M0 finding), and nothing in them compiles.
    static func truncateSwiftFiles(under directory: String) {
        for file in swiftFiles(under: directory) {
            truncate(file)
        }
    }

    static func truncate(_ path: String) {
        write(Data(), to: path)
    }

    static func write(_ contents: Data, to path: String) {
        FileManager.default.createFile(atPath: path, contents: contents)
    }

    /// Every `.swift` file under `directory`, sorted.
    static func swiftFiles(under directory: String) -> [String] {
        guard let enumerator = FileManager.default.enumerator(atPath: directory) else {
            return []
        }
        return enumerator.compactMap { $0 as? String }
            .filter { $0.hasSuffix(".swift") }
            .map { FilePath.join(directory, $0) }
            .sorted()
    }
}
