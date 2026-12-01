import Foundation

/// Spells the paths a runner reports relative to the package root, so readings of the same
/// tree in different worktrees agree (NFR-1, §11.3 invariant 2).
struct PackagePaths: Sendable {
    /// The package root as the runner spells it, without a trailing slash; `nil` keeps paths.
    var root: String?

    init(root: String?) {
        var trimmed = root
        while let value = trimmed, value.count > 1, value.hasSuffix("/") {
            trimmed = String(value.dropLast())
        }
        self.root = trimmed
    }

    /// `path` relative to the root when it lies under it, else `fallback` (the runner's
    /// `Module/File.swift` file ID), else `path` unchanged.
    func relative(_ path: String?, fallback: String? = nil) -> String? {
        if let path, let root {
            for spelling in Self.spellings(of: root) where path.hasPrefix(spelling + "/") {
                return String(path.dropFirst(spelling.count + 1))
            }
        }
        return fallback ?? path
    }

    /// `text` with every `<root>/` removed, so a crash line or log names package paths
    /// relative to the root (E10).
    func scrub(_ text: String) -> String {
        guard let root else {
            return text
        }
        var scrubbed = text
        for spelling in Self.spellings(of: root).sorted(by: { $0.count > $1.count }) {
            scrubbed = scrubbed.replacingOccurrences(of: spelling + "/", with: "")
        }
        return scrubbed
    }

    /// macOS reports `/tmp` and `/var` under `/private`; accept either spelling.
    private static func spellings(of root: String) -> [String] {
        if root.hasPrefix("/private/") {
            return [root, String(root.dropFirst("/private".count))]
        }
        return [root, "/private" + root]
    }
}
