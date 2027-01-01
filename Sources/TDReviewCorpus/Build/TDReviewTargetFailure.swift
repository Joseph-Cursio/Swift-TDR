/// A test target EX-4's repair gave up (DNC(target)) in revid's report.
struct TDReviewTargetFailure: Decodable, Hashable, Sendable {
    var target: String
    var reason: String
}
