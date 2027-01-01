/// One row of TD-Review's report, read for its cells keyed by arm.
struct TDReviewRow: Decodable, Hashable, Sendable {
    var cells: [String: TDReviewCell]
}
