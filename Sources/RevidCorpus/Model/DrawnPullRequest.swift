/// A pull request a draw selected, with its pinned commits and inclusion integers.
public struct DrawnPullRequest: Codable, Hashable, Sendable {
    /// `owner/name#N`.
    public var id: String
    /// The repository's `databaseId`.
    public var databaseId: Int
    /// The pull request number.
    public var number: Int
    /// The pull request's web address.
    public var url: String
    /// The UTC day it merged: EX-10's resolution cutoff for it.
    public var mergedDay: CorpusDay
    /// The merge commit: the landed pair's head.
    public var mergeCommit: String
    /// The merge commit's parents.
    public var mergeParents: [String]
    /// The pull request head's commit.
    public var headRefOid: String
    /// The base branch's commit GitHub recorded.
    public var baseRefOid: String
    /// The pull request's commits.
    public var commitCount: Int
    /// The inclusion integers.
    public var inclusion: InclusionIntegers
}
