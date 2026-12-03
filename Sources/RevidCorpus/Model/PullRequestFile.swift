/// `prs/<database_id>.json`: one repository's merged pull requests inside the frame's window.
/// Pull requests merged outside the window are only counted. A selected repository GitHub no longer
/// resolves at draw time has `unavailable` set, no pull requests and zero counts.
public struct PullRequestFile: Codable, Hashable, Sendable {
    /// The repository's `databaseId`.
    public var databaseId: Int
    /// The repository's `owner/name` at fetch time.
    public var nameWithOwner: String
    /// The default branch at frame time, which the ordinary rule compares with.
    public var defaultBranch: String
    /// The frame's day.
    public var asOf: CorpusDay
    /// The window's first day.
    public var windowStart: CorpusDay
    /// The window's last day.
    public var windowEnd: CorpusDay
    /// Merged pull requests fetched, inside and outside the window.
    public var fetchedMergedTotal: Int
    /// Merged pull requests outside the window (not listed).
    public var outsideWindowCount: Int
    /// In-window merged pull requests, sorted by number.
    public var prs: [PullRequestRecord]
    /// Why the repository could not be enumerated at draw time; absent for a fetched repository.
    public var unavailable: PullRequestUnavailability?
}
