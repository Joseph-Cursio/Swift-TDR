/// A source location in revid's report (`IssueLocation`).
struct TDReviewIssueLocation: Decodable, Hashable, Sendable {
    var path: String
    var line: Int
    var column: Int?
}
