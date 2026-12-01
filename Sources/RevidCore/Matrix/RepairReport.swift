/// EX-4: what load-failure repair did in one arm, reported per round.
public struct RepairReport: Hashable, Sendable, Codable {
    public var rounds: [RepairRound]
    /// Sorted by target.
    public var failedTargets: [TargetFailure]

    public init(rounds: [RepairRound] = [], failedTargets: [TargetFailure] = []) {
        self.rounds = rounds
        self.failedTargets = failedTargets.sorted { $0.target < $1.target }
    }

    /// Every unit excluded, sorted.
    public var excluded: [String] {
        Array(Set(rounds.flatMap(\.excluded))).sorted()
    }

    /// Whether repair changed anything: a unit excluded or a target given up.
    public var repaired: Bool {
        !excluded.isEmpty || !failedTargets.isEmpty
    }
}
