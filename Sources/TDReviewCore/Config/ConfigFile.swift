/// Where a run's configuration came from (E57).
public enum ConfigFile: Hashable, Sendable {
    /// `.td-review.yml` in the base commit's tree, at the package root.
    case base(path: String, commit: String)
    /// A file named with `--config`.
    case explicit(path: String)
    /// The base commit has no `.td-review.yml`.
    case none(path: String, commit: String)

    /// What a key set by this file names as its source: `--config` for an explicit file, whose
    /// path the header's first line gives.
    public var entrySource: String {
        if case .explicit = self {
            return "--config"
        }
        return label
    }

    /// The name the header and errors use.
    public var label: String {
        switch self {
        case let .base(path, commit): "\(path) at base \(commit.prefix(7))"
        case .explicit(let path): "\(path) (--config)"
        case let .none(path, commit): "no \(path) at base \(commit.prefix(7))"
        }
    }
}
