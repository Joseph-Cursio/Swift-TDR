/// What `corpus fetch` got for one drawn pull request.
public struct FetchedPullRequest: Codable, Hashable, Sendable {
    /// `owner/name#N`.
    public var id: String
    /// Whether `refs/pull/<N>/head` was fetched into `refs/corpus/pull/<N>`.
    public var pullRef: Bool
    /// The merge commit, its parents and the pull request's head commit that are still missing, sorted.
    public var missingCommits: [String]
    /// Submodule commits still missing, as `<path>@<commit>`, sorted (E13).
    public var missingSubmodules: [String]
}
