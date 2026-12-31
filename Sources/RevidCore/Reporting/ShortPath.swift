/// RP-3: a path by its shortest suffix that no other path of the run shares.
public enum ShortPath {
    /// RP-3: `path`'s shortest trailing components that no other path in `paths` ends with.
    public static func of(_ path: String, among paths: [String]) -> String {
        let components = path.split(separator: "/").map(String.init)
        let others = Set(paths).subtracting([path])
        for count in 1...max(components.count, 1) {
            let suffix = components.suffix(count).joined(separator: "/")
            if !others.contains(where: { $0 == suffix || $0.hasSuffix("/" + suffix) }) {
                return suffix
            }
        }
        return path
    }

    /// E125: every path a report shortens another against, once each: the changed ones, the hunks', the changed
    /// helpers' files (E106) and the support files. The headline, the table and the hunk view share it, so a file has
    /// one name. A changed support file is a cause of every test in its target, so repeating it per row would be slow.
    static func all(rows: [MatrixRow], changedPaths: [ChangedPath], hunks: [ProductionHunk]) -> [String] {
        var paths = Set(changedPaths.map(\.path)).union(hunks.map(\.path))
        for row in rows {
            paths.formUnion(row.facts.changedHelperFiles)
            paths.formUnion(row.facts.supportCauses.lazy.map(\.path))
        }
        return paths.sorted()
    }
}
