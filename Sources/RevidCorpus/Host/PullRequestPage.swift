/// One page of a repository's merged pull requests.
struct PullRequestPage: Decodable, Hashable, Sendable {
    /// The `repository` payload.
    struct Payload: Decodable, Hashable, Sendable {
        var repository: Repository?
    }

    /// The repository and its pull requests connection.
    struct Repository: Decodable, Hashable, Sendable {
        var databaseId: Int
        var pullRequests: Connection
    }

    /// `pullRequests(...)`.
    struct Connection: Decodable, Hashable, Sendable {
        var totalCount: Int
        var pageInfo: PageInfo
        var nodes: [PullRequestNode]
    }

    /// `pageInfo`.
    struct PageInfo: Decodable, Hashable, Sendable {
        var hasNextPage: Bool
        var endCursor: String?
    }

    var databaseId: Int
    var nodes: [PullRequestNode]
    var hasNextPage: Bool
    var endCursor: String?
}
