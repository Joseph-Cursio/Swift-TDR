/// Why a repository a draw selected could not be enumerated at draw time, though the frozen frame lists
/// it as eligible. The repository stays drawn, with 0 pull requests available and this reason
/// recorded: it is never re-rolled or replaced (§13.3, E107).
public enum PullRequestUnavailability: String, Codable, CaseIterable, Hashable, Sendable {
    /// GitHub no longer resolves the frame's `owner/name` (deleted, made private, or renamed away
    /// with no redirect): a null `repository` with a `NOT_FOUND` error.
    case notFound = "not-found"
    /// GitHub resolves the frame's `owner/name` but refuses access (access-blocked, for example by a
    /// takedown, or protected): a null `repository` with a `FORBIDDEN` error, the state the frame reads
    /// as the exclusion `inaccessible`.
    case inaccessible
    /// The frame's `owner/name` now resolves to a repository with another `databaseId`.
    case identityChanged = "identity-changed"
}
