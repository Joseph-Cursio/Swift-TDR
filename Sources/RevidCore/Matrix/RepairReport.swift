/// EX-4: what load-failure repair did in one arm, reported per round.
public struct RepairReport: Hashable, Sendable, Codable {
    public var rounds: [RepairRound]
    /// Sorted by target.
    public var failedTargets: [TargetFailure]
    /// E145: the files emptied whole because leaving their tests out didn't work. Never encoded, as the disclosures
    /// say so.
    public var wholeFiles: [WholeFileRepair] = []

    private enum CodingKeys: String, CodingKey {
        case rounds, failedTargets
    }

    public init(rounds: [RepairRound] = [], failedTargets: [TargetFailure] = []) {
        self.rounds = rounds
        self.failedTargets = failedTargets.sorted { $0.target < $1.target }
    }

    /// Every unit excluded, sorted.
    public var excluded: [String] {
        Array(Set(rounds.flatMap(\.excluded))).sorted()
    }

    /// E145: every test left out of a unit that was kept, by file, then test. A unit excluded later counts as a unit.
    public var leftOut: [LeftOutTest] {
        let units = Set(excluded)
        return Set(rounds.flatMap(\.leftOut)).filter { !units.contains($0.file) }.sorted(by: LeftOutTest.precedes)
    }

    /// Whether repair changed anything: a unit excluded, a test left out or a target given up.
    public var repaired: Bool {
        !excluded.isEmpty || !leftOut.isEmpty || !failedTargets.isEmpty
    }
}
