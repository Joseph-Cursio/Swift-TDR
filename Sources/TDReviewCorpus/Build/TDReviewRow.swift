/// One row of revid's report, read for its cells keyed by arm.
struct TDReviewRow: Decodable, Hashable, Sendable {
    var cells: [String: TDReviewCell]
}
