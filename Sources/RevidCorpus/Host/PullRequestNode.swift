/// The pull-request fields the corpus reads, as GitHub's GraphQL API returns them. The title is read
/// only to derive the revert exclusion and is never stored; nor is the author's login.
public struct PullRequestNode: Decodable, Hashable, Sendable {
    /// `mergeCommit { oid parents(first: 2) { nodes { oid } } }`.
    public struct MergeCommit: Decodable, Hashable, Sendable {
        /// The merge commit.
        public var oid: String
        /// Its parents.
        public var parents: Parents
    }

    /// `parents(first: 2) { nodes { oid } }`.
    public struct Parents: Decodable, Hashable, Sendable {
        /// The parent commits, each `{ oid }`.
        public var nodes: [[String: String]]
    }

    /// A connection's `totalCount`.
    public struct Count: Decodable, Hashable, Sendable {
        /// The count.
        public var totalCount: Int
    }

    /// The fields, in GraphQL syntax.
    static let selection = """
        number mergedAt baseRefName baseRef { name } baseRefOid headRefOid \
        mergeCommit { oid parents(first: 2) { nodes { oid } } } \
        commits { totalCount } author { __typename login } title
        """

    /// The number.
    public var number: Int
    /// `mergedAt`.
    public var mergedAt: String?
    /// The base branch's name.
    public var baseRefName: String
    /// `baseRef { name }`: the base branch as it exists now; nil when it no longer exists (deleted, or
    /// renamed: GitHub retargets only open pull requests, so a merged one keeps the old name).
    public var baseRef: [String: String]?
    /// The base branch's commit.
    public var baseRefOid: String
    /// The head's commit.
    public var headRefOid: String
    /// The merge commit.
    public var mergeCommit: MergeCommit?
    /// The commit count.
    public var commits: Count
    /// `author { __typename login }`; nil for a deleted account.
    public var author: [String: String]?
    /// The title (read, never stored).
    public var title: String

    /// The merge commit's parents.
    public var mergeParents: [String] {
        mergeCommit?.parents.nodes.compactMap { $0["oid"] } ?? []
    }
}
