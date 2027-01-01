/// What `corpus fetch` got for one drawn pull request.
public struct FetchedPullRequest: Codable, Hashable, Sendable {
    /// `owner/name#N`.
    public var id: String
    /// Whether `refs/pull/<N>/head` was fetched into `refs/corpus/pull/<N>`.
    public var pullRef: Bool
    /// The merge commit, its parents and the pull request's head commit that the remote does not have,
    /// sorted.
    public var missingCommits: [String]
    /// Submodule commits no remote has, as `<path>@<commit>`, sorted (E13).
    public var missingSubmodules: [String]
    /// The pull ref, commits and submodule commits whose fetch got no answer (a failed connection, after
    /// the retries): whether the remote has them is not known.
    public var unfetched: [String]
    /// git's message for the first of `unfetched`.
    public var detail: String?

    /// A pull request with the given results; by default none was asked for.
    public init(
        id: String,
        pullRef: Bool = false,
        missingCommits: [String] = [],
        missingSubmodules: [String] = [],
        unfetched: [String] = [],
        detail: String? = nil
    ) {
        self.id = id
        self.pullRef = pullRef
        self.missingCommits = missingCommits
        self.missingSubmodules = missingSubmodules
        self.unfetched = unfetched
        self.detail = detail
    }
}
