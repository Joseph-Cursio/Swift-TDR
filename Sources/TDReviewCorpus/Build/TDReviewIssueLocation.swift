/// A source location in TD-Review's report (`IssueLocation`).
struct TDReviewIssueLocation: Decodable, Hashable, Sendable {
    var path: String
    var line: Int
    var column: Int?
}
