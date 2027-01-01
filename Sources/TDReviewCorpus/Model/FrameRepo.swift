/// One line of `frame-repos.jsonl`: a frame URL and what GitHub said about it at frame time.
public struct FrameRepo: Codable, Hashable, Sendable {
    /// The URL as the package list spells it.
    public var url: String
    /// GitHub's repository `databaseId`, stable across renames; nil when not found.
    public var databaseId: Int?
    /// The repository's current `owner/name`, which differs from the URL after a rename.
    public var nameWithOwner: String?
    /// The default branch's name at frame time.
    public var defaultBranch: String?
    /// The default branch's commit at frame time.
    public var defaultBranchOid: String?
    /// Whether the URL is a frame unit.
    public var status: RepoStatus
    /// Why it is excluded, when it is.
    public var exclusion: RepoExclusion?
    /// Merged pull requests of all time (GitHub's `totalCount`).
    public var mergedPrTotal: Int?
    /// The split of an eligible repository.
    public var split: CorpusSplit?
    /// Why an eligible repository is in its split.
    public var splitReason: SplitReason?
}
