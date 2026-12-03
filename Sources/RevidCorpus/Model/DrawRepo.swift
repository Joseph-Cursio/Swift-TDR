/// A repository a draw selected, in rank order.
public struct DrawRepo: Codable, Hashable, Sendable {
    /// The repository's `databaseId`.
    public var databaseId: Int
    /// Its `owner/name` in the frame.
    public var nameWithOwner: String
    /// The draw's rank hash for it.
    public var rankHash: String
    /// Ordinary pull requests not in an earlier draw.
    public var prsAvailable: Int
    /// Pull requests drawn from it.
    public var prsDrawn: Int
    /// Why it could not be enumerated at draw time (its pull-request file's reason); it stays drawn,
    /// with 0 available. Absent for an enumerated repository.
    public var unavailable: PullRequestUnavailability?
}
