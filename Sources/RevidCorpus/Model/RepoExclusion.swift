/// Why a frame URL is not a sampling unit. Each reason is counted in the frame header; none is
/// dropped silently (§13.3).
public enum RepoExclusion: String, Codable, CaseIterable, Hashable, Sendable {
    /// The URL does not parse as a GitHub repository, or GitHub could not resolve it.
    case notFound = "not-found"
    /// A later URL (in sorted URL order) resolving to a repository an earlier URL already names.
    case duplicate
    /// The repository is archived.
    case archived
    /// The repository is a fork.
    case fork
    /// The repository is a mirror.
    case mirror
    /// The repository has no default branch.
    case noDefaultBranch = "no-default-branch"
    /// GitHub resolves the URL but refuses access to it (a `FORBIDDEN` error: an access-blocked
    /// repository, or one behind an organisation policy the caller does not meet).
    case inaccessible
}
