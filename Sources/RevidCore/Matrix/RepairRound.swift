/// EX-4: one round of load-failure repair: which build ran and which units it excluded.
public struct RepairRound: Hashable, Sendable, Codable {
    /// 1 for the whole build; later rounds count per target.
    public var number: Int
    /// The target built alone, or `nil` for the whole build.
    public var target: String?
    /// Units excluded after this round, sorted.
    public var excluded: [String]
    /// Distinct diagnostics the round's build reported in those units.
    public var diagnostics: Int

    public init(number: Int, target: String?, excluded: [String], diagnostics: Int) {
        self.number = number
        self.target = target
        self.excluded = excluded.sorted()
        self.diagnostics = diagnostics
    }
}
