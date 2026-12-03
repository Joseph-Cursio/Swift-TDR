/// A pull request's identity across renames: its repository's `databaseId` and its number.
struct PullRequestKey: Hashable, Sendable {
    var databaseId: Int
    var number: Int
}
