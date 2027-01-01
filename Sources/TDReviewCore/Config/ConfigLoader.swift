import Foundation

/// E57: where a run's `.td-review.yml` comes from. By default it is the base commit's file at the
/// package root, read from the committed tree (NFR-4), so a PR cannot loosen the evidence about
/// itself: a PR that adds its own regressing test to `known_flaky` changes nothing until it is
/// merged (as TK-3 reads providers' configs at base). `--config <file>` names a file instead.
public enum ConfigLoader {
    /// CF-1's file name.
    public static let fileName = ".td-review.yml"
    /// Its name while the tool was called revid (E150).
    public static let formerFileName = ".revid.yml"

    /// A loaded configuration, where it came from and what the header should warn about.
    public struct Loaded: Sendable {
        public var config: TDReviewConfig
        public var file: ConfigFile
        public var warnings: [String]
        /// What the pull request does to the known-flaky list (E128); nothing under `--config`.
        public var knownFlakyChange = KnownFlakyChange()
        /// Those of ``warnings`` in which every text from the repository is quoted already (D22).
        public var quotedWarnings: Set<String> = []
    }

    /// The configuration for a run between `base` and `head` (full SHAs).
    ///
    /// - Parameter explicitPath: `--config`'s file, read from disk; `nil` reads the base commit's.
    /// - Throws: ``ConfigError`` for a file TD-Review cannot use or cannot read, or that has the former name;
    ///   ``GitError``.
    public static func load(
        repository: GitRepository, base: String, head: String, packagePrefix: String, explicitPath: String?
    ) throws -> Loaded {
        let prefix = ChangedPathDiff.normalisedPrefix(packagePrefix)
        let path = prefix.isEmpty ? fileName : "\(prefix)/\(fileName)"
        let formerPath = prefix.isEmpty ? formerFileName : "\(prefix)/\(formerFileName)"
        let (baseBlobs, headBlobs) = (
            try repository.tree(at: base, under: prefix).blobs, try repository.tree(at: head, under: prefix).blobs
        )
        let (baseBlob, headBlob) = (baseBlobs[path], headBlobs[path])
        if let explicitPath {
            let file = ConfigFile.explicit(path: explicitPath)
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: explicitPath)) else {
                throw ConfigError(origin: file.label, message: "cannot read the file")
            }
            return Loaded(config: try parse(data, origin: file.label), file: file, warnings: [])
        }
        var warnings: [String] = []
        if baseBlob == nil, baseBlobs[formerPath] != nil {
            throw ConfigError(
                origin: ConfigFile.base(path: formerPath, commit: base).label,
                message: "TD-Review was called revid, and its settings file is now \(fileName). Rename it on the base "
                    + "branch and bring this branch up to date, or pass the file your checkout has with --config"
            )
        }
        if headBlob == nil, headBlobs[formerPath] != nil {
            warnings.append("the PR leaves \(formerPath) and no \(fileName): once it is merged, TD-Review stops until "
                + "the file is renamed to \(fileName)")
        }
        if baseBlob != headBlob {
            warnings.append("the PR changes \(path); TD-Review reads the base commit's (E57), so the change applies "
                + "once it is merged, or now with --config")
        }
        let file = baseBlob.map { _ in ConfigFile.base(path: path, commit: base) } ?? .none(path: path, commit: base)
        var loaded = Loaded(
            config: try config(baseBlob, in: repository, origin: file.label), file: file, warnings: warnings
        )
        if baseBlob != headBlob {
            let forks = (try? repository.mergeBases(base, head)) ?? []
            let blobs = Set(try forks.map { try repository.tree(at: $0, under: prefix).blobs[path] })
            let versions = ListVersions(
                path: path, hasFork: blobs.count == 1, fork: blobs.first.flatMap(\.self), base: baseBlob, head: headBlob
            )
            try compareLists(versions, in: repository, into: &loaded)
        }
        return loaded
    }

    /// The configuration in `blob`; the defaults when there is no such file.
    static func config(
        _ blob: String?, in repository: GitRepository, origin: String
    ) throws -> TDReviewConfig {
        guard let blob else {
            return TDReviewConfig()
        }
        return try parse(try contents(blob, in: repository), origin: origin)
    }

    static func contents(_ blob: String, in repository: GitRepository) throws -> Data {
        try repository.contents(ofBlobs: [blob])[blob] ?? Data()
    }

    static func parse(
        _ data: Data, origin: String, repeatSearches: Int = RepeatedKey.renameLimit
    ) throws -> TDReviewConfig {
        guard let text = String(bytes: data, encoding: .utf8) else {
            throw ConfigError(origin: origin, message: "the file is not UTF-8")
        }
        return try TDReviewConfig.parse(text, origin: origin, repeatSearches: repeatSearches)
    }
}
