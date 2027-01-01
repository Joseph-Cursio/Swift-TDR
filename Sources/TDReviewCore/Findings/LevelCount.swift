/// A count of rows at one level (FI-10, RP-2).
public struct LevelCount: Hashable, Sendable, Codable {
    public var level: VerdictLevel
    public var count: Int

    public init(level: VerdictLevel, count: Int) {
        self.level = level
        self.count = count
    }

    /// Counts by level in display order, zeros omitted.
    public static func counts(_ levels: [VerdictLevel]) -> [Self] {
        VerdictLevel.allCases.compactMap { level in
            let matching = levels.count { $0 == level }
            return matching > 0 ? Self(level: level, count: matching) : nil
        }
    }
}
