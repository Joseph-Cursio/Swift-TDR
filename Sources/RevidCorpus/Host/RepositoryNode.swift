/// The repository fields the frame reads, as GitHub's GraphQL API returns them.
struct RepositoryNode: Decodable, Hashable, Sendable {
    /// `defaultBranchRef { name target { oid } }`.
    struct BranchRef: Decodable, Hashable, Sendable {
        var name: String
        var target: [String: String]?
    }

    /// A connection's `totalCount`.
    struct Count: Decodable, Hashable, Sendable {
        var totalCount: Int
    }

    /// The fields, in GraphQL syntax.
    static let selection = """
        databaseId nameWithOwner isArchived isFork isMirror \
        defaultBranchRef { name target { oid } } pullRequests(states: MERGED) { totalCount }
        """

    var databaseId: Int
    var nameWithOwner: String
    var isArchived: Bool
    var isFork: Bool
    var isMirror: Bool
    var defaultBranchRef: BranchRef?
    var pullRequests: Count
}
