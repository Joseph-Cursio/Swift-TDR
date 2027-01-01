/// D19, E84: which manifest file SwiftPM would read for the supported toolchain (§12.8),
/// following SwiftPM's `ManifestLoader.findManifest`.
///
/// 1. `Package@swift-6.4.0.swift`, `Package@swift-6.4.swift` or `Package@swift-6.swift` (the
///    toolchain's exact keys, in that order) is read whenever it exists, with no tools-version
///    check.
/// 2. Otherwise the candidate is the version-specific `Package@swift-<major>[.<minor>[.<patch>]].swift`
///    at the package root with the highest version not above the toolchain's. It is read when
///    its declared `swift-tools-version` is above `Package.swift`'s (a candidate named below 4.0
///    counts as 3.1, and so does a `Package.swift` with no specification), or when
///    `Package.swift`'s is not supported (below 4.0 or above 6.4). Otherwise, equal versions
///    included, `Package.swift` is read.
/// 3. Without a candidate, `Package.swift` is read.
///
/// Tools versions are read as SwiftPM reads them (``ManifestToolsVersion``). Where SwiftPM
/// stops with an error (a malformed specification in either file, or none in the candidate),
/// the package does not load under SwiftPM, and TD-Review keeps the candidate.
public enum ManifestSelection {
    /// D19: the toolchain version TD-Review selects manifests for (Swift 6.4).
    public static let toolchainVersion = [6, 4, 0]

    /// The manifest file name SwiftPM would pick among `paths` (package-relative), or `nil`
    /// when there is no `Package.swift` at the root, which SwiftPM requires (D23). `text` gives
    /// a root manifest's contents (`nil` when unreadable, which reads as malformed).
    public static func manifestName(among paths: [String], text: (String) -> String?) -> String? {
        guard paths.contains("Package.swift") else { return nil }
        if let exact = exactMatch(among: paths) { return exact }
        guard let candidate = candidate(among: paths), let named = version(ofManifest: candidate) else {
            return "Package.swift"
        }
        let regular: [Int]? = switch ManifestToolsVersion(manifest: text("Package.swift") ?? "") {
        case .version(let version): version
        case .unmarked: [3, 1, 0]
        case .malformed: nil
        }
        let declared: [Int]?
        if isAbove([4, 0, 0], named) {
            declared = [3, 1, 0]
        } else if case .version(let version) = ManifestToolsVersion(manifest: text(candidate) ?? "") {
            declared = version
        } else {
            declared = nil
        }
        guard let declared, let regular, !isAbove(declared, regular) else { return candidate }
        let supported = !isAbove([4, 0, 0], regular) && !isAbove(regular, toolchainVersion)
        return supported ? "Package.swift" : candidate
    }

    /// The root manifests `manifestName(among:text:)` reads for `paths`: the exact-key manifest
    /// alone if there is one, else `Package.swift` and the version-specific candidate, if any.
    public static func manifestsToRead(among paths: [String]) -> [String] {
        guard paths.contains("Package.swift") else { return [] }
        if let exact = exactMatch(among: paths) { return [exact] }
        return ["Package.swift"] + (candidate(among: paths).map { [$0] } ?? [])
    }

    /// SwiftPM's `versionSpecificKeys` for the toolchain, as file names: `Package@swift-6.4.0.swift`,
    /// `Package@swift-6.4.swift`, `Package@swift-6.swift`; the first in `paths`, if any.
    static func exactMatch(among paths: [String]) -> String? {
        let (major, minor, patch) = (toolchainVersion[0], toolchainVersion[1], toolchainVersion[2])
        let keys = ["\(major).\(minor).\(patch)", "\(major).\(minor)", "\(major)"]
        return keys.map { "Package@swift-\($0).swift" }.first(where: paths.contains)
    }

    /// The version-specific manifest with the highest version not above the toolchain's; for
    /// equal versions (`5` and `5.0`), the longer spelling, then by name (SwiftPM keeps whichever
    /// its directory listing gives last, so TD-Review fixes an order).
    static func candidate(among paths: [String]) -> String? {
        let candidates = paths.compactMap { path -> (version: [Int], name: String)? in
            guard let version = version(ofManifest: path), !isAbove(version, toolchainVersion) else { return nil }
            return (version, path)
        }
        let best = candidates.max { lhs, rhs in
            if lhs.version != rhs.version { return isAbove(rhs.version, lhs.version) }
            if lhs.name.count != rhs.name.count { return lhs.name.count < rhs.name.count }
            return lhs.name > rhs.name
        }
        return best?.name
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
