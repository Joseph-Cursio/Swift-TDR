/// An arm's EX-4 repair in TD-Review's report (`repair`).
struct TDReviewRepair: Decodable, Hashable, Sendable {
    var rounds: [TDReviewRepairRound]
    var failedTargets: [TDReviewTargetFailure]

    /// The distinct files repair excluded, whole or a test of them.
    var excludedFiles: Int {
        Set(rounds.flatMap(\.files)).count
    }

    /// Whether repair changed anything: a file excluded or a target given up (SW-11).
    var repaired: Bool {
        excludedFiles > 0 || !failedTargets.isEmpty
    }
}
