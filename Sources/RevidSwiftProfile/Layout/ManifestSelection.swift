/// D19: which manifest file SwiftPM would read for the supported toolchain (§12.8).
///
/// SwiftPM prefers a version-specific `Package@swift-<major>[.<minor>[.<patch>]].swift` at
/// the package root: the one with the highest version not above the running toolchain's.
/// Without one, it reads `Package.swift`.
public enum ManifestSelection {
    /// D19: the toolchain version revid selects manifests for (Swift 6.4).
    public static let toolchainVersion = [6, 4, 0]

    /// The manifest file name SwiftPM would pick among `paths` (package-relative), or `nil`
    /// when there is no `Package.swift` at the root, which SwiftPM requires (D23).
    public static func manifestName(among paths: [String]) -> String? {
        guard paths.contains("Package.swift") else { return nil }
        let candidates = paths.compactMap { path -> (version: [Int], name: String)? in
            guard let version = version(ofManifest: path), !isAbove(version, toolchainVersion) else { return nil }
            return (version, path)
        }
        // Highest version first; for equal versions (`6` and `6.0`), the longer spelling, then by name.
        let best = candidates.max { lhs, rhs in
            if lhs.version != rhs.version { return isAbove(rhs.version, lhs.version) }
            if lhs.name.count != rhs.name.count { return lhs.name.count < rhs.name.count }
            return lhs.name > rhs.name
        }
        return best?.name ?? "Package.swift"
    }

    /// The version in a root-level `Package@swift-<version>.swift`, padded to three parts;
    /// `nil` for any other name.
    static func version(ofManifest name: String) -> [Int]? {
        let prefix = "Package@swift-"
        let suffix = ".swift"
        guard name.hasPrefix(prefix), name.hasSuffix(suffix), !name.contains("/"),
              name.count > prefix.count + suffix.count else {
            return nil
        }
        let text = name.dropFirst(prefix.count).dropLast(suffix.count)
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var numbers: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }), let number = Int(part) else {
                return nil
            }
            numbers.append(number)
        }
        return numbers + Array(repeating: 0, count: 3 - numbers.count)
    }

    /// Whether version `lhs` is above `rhs` (both three parts).
    private static func isAbove(_ lhs: [Int], _ rhs: [Int]) -> Bool {
        rhs.lexicographicallyPrecedes(lhs)
    }
}
