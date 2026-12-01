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
}
