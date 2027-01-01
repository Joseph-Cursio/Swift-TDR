/// TD-Review's report header (RP-1), read for its arms and disclosure lines.
struct TDReviewReportHeader: Decodable, Hashable, Sendable {
    var arms: [TDReviewArmEntry]
    var disclosures: [String]?
}
