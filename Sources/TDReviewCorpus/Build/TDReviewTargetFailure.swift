/// A test target EX-4's repair gave up (DNC(target)) in TD-Review's report.
struct TDReviewTargetFailure: Decodable, Hashable, Sendable {
    var target: String
    var reason: String
}
