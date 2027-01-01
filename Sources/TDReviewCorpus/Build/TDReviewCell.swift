/// One cell of TD-Review's report, read for its label and issues: a DNC(unit) or DNC(collateral) cell's
/// issue details are the compiler diagnostics that made repair exclude its file (EX-4).
struct TDReviewCell: Decodable, Hashable, Sendable {
    var label: String
    var issues: [TDReviewIssue]?
}
