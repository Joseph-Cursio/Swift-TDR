import Foundation

/// E57: where a run's `.revid.yml` comes from. By default it is the base commit's file at the
/// package root, read from the committed tree (NFR-4), so a PR cannot loosen the evidence about
/// itself: a PR that adds its own regressing test to `known_flaky` changes nothing until it is
/// merged (as TK-3 reads providers' configs at base). `--config <file>` names a file instead.
public enum ConfigLoader {
    /// CF-1's file name (a placeholder in the PRD, kept).
    public static let fileName = ".revid.yml"

    /// A loaded configuration, where it came from and what the header should warn about.
    public struct Loaded: Sendable {
        public var config: RevidConfig
        public var file: ConfigFile
        public var warnings: [String]
    }

    /// The configuration for a run between `base` and `head` (full SHAs).
    ///
    /// - Parameter explicitPath: `--config`'s file, read from disk; `nil` reads the base commit's.
    /// - Throws: ``ConfigError`` for a file revid cannot use or cannot read; ``GitError``.
    public static func load(
        repository: GitRepository, base: String, head: String, packagePrefix: String, explicitPath: String?
    ) throws -> Loaded {
        let prefix = ChangedPathDiff.normalisedPrefix(packagePrefix)
        let path = prefix.isEmpty ? fileName : "\(prefix)/\(fileName)"
        let baseBlob = try repository.tree(at: base, under: prefix).blobs[path]
        let headBlob = try repository.tree(at: head, under: prefix).blobs[path]
        if let explicitPath {
            let file = ConfigFile.explicit(path: explicitPath)
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: explicitPath)) else {
                throw ConfigError(origin: file.label, message: "cannot read the file")
            }
            return Loaded(config: try parse(data, file: file), file: file, warnings: [])
        }
        var warnings: [String] = []
        if baseBlob != headBlob {
            warnings.append("the PR changes \(path); revid reads the base commit's (E57), so the change applies "
                + "once it is merged, or now with --config")
        }
        guard let baseBlob else {
            return Loaded(config: RevidConfig(), file: .none(path: path, commit: base), warnings: warnings)
        }
        let file = ConfigFile.base(path: path, commit: base)
        let data = try repository.contents(ofBlobs: [baseBlob])[baseBlob] ?? Data()
        return Loaded(config: try parse(data, file: file), file: file, warnings: warnings)
    }

    static func parse(_ data: Data, file: ConfigFile) throws -> RevidConfig {
        guard let text = String(bytes: data, encoding: .utf8) else {
            throw ConfigError(origin: file.label, message: "the file is not UTF-8")
        }
        return try RevidConfig.parse(text, origin: file.label)
    }
}
