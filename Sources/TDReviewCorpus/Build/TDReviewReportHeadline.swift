/// TD-Review's report headline (RP-2), read for EX-13's broken base and E100's failed head build.
struct TDReviewReportHeadline: Decodable, Hashable, Sendable {
    var baseBroken: String?
    var headBroken: String?
}
