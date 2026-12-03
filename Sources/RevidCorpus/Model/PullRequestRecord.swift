/// One merged pull request inside the window, in `prs/<database_id>.json`. Titles and bodies are
/// never stored; only the exclusion derived from them is.
public struct PullRequestRecord: Codable, Hashable, Sendable {
    /// The pull request number.
    public var number: Int
    /// `mergedAt` as GitHub gives it (ISO 8601, UTC).
    public var mergedAt: String
    /// The UTC calendar day of `mergedAt`.
    public var mergedDay: CorpusDay
    /// The base branch's name.
    public var baseRef: String
    /// The base branch's commit when the pull request was last updated.
    public var baseRefOid: String
    /// The pull request head's commit.
    public var headRefOid: String
    /// The merge commit (`mergeCommit`), when GitHub records one.
    public var mergeCommit: String?
    /// The merge commit's parents (at most two).
    public var mergeParents: [String]
    /// The pull request's commits.
    public var commitCount: Int
    /// Who opened it.
    public var authorKind: AuthorKind
    /// Whether it is ordinary.
    public var ordinary: Bool
    /// Why it is not ordinary, when it is not.
    public var exclusion: PullRequestExclusion?
}
