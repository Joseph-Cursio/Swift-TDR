/// The paths that differ between two committed trees of one package (IN-6's input).
///
/// Language-neutral: it compares blob SHAs only. Classifying the paths is the profile's
/// `classify_paths` operation.
public enum ChangedPathDiff {
    /// Every path under `packagePrefix` that was added, deleted or modified (by blob SHA)
    /// between `base` and `head`, relative to the package root and sorted by path (NFR-1).
    ///
    /// `base` and `head` map repository-relative paths to blob SHAs, as
    /// ``GitRepository/blobs(at:under:)`` returns them. Paths outside the prefix are ignored.
    /// A prefix of `""` (or `.`) is the repository root.
    public static func changes(
        base: [String: String],
        head: [String: String],
        packagePrefix: String
    ) -> [(path: String, change: ChangedPath.Change)] {
        let directory = normalisedPrefix(packagePrefix)
        var changes: [String: ChangedPath.Change] = [:]
        for (repoPath, baseSHA) in base {
            guard let path = packageRelativePath(repoPath, prefix: directory) else { continue }
            if let headSHA = head[repoPath] {
                if headSHA != baseSHA { changes[path] = .modified }
            } else {
                changes[path] = .deleted
            }
        }
        for repoPath in head.keys where base[repoPath] == nil {
            guard let path = packageRelativePath(repoPath, prefix: directory) else { continue }
            changes[path] = .added
        }
        return changes
            .sorted { $0.key < $1.key }
            .map { (path: $0.key, change: $0.value) }
    }

    /// `repoPath` relative to the package directory `prefix`, or `nil` when it lies outside it.
    public static func packageRelativePath(_ repoPath: String, prefix: String) -> String? {
        let directory = normalisedPrefix(prefix)
        guard !directory.isEmpty else { return repoPath }
        guard repoPath.hasPrefix(directory + "/") else { return nil }
        return String(repoPath.dropFirst(directory.count + 1))
    }

    /// A repository-relative directory without a leading `./` or trailing `/`; `""` for the root.
    public static func normalisedPrefix(_ prefix: String) -> String {
        prefix.split(separator: "/", omittingEmptySubsequences: true)
            .filter { $0 != "." }
            .joined(separator: "/")
    }
}
