/// An arm's EX-4 repair in revid's report (`repair`).
struct RevidRepair: Decodable, Hashable, Sendable {
    var rounds: [RevidRepairRound]
    var failedTargets: [RevidTargetFailure]

    /// The distinct files repair excluded, whole or a test of them.
    var excludedFiles: Int {
        Set(rounds.flatMap(\.files)).count
    }

    /// Whether repair changed anything: a file excluded or a target given up (SW-11).
    var repaired: Bool {
        excludedFiles > 0 || !failedTargets.isEmpty
    }
}
