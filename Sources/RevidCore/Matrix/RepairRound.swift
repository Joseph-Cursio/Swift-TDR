/// EX-4: one round of load-failure repair: which build ran and what was excluded after it.
public struct RepairRound: Hashable, Sendable, Codable {
    /// 1 for the whole build; later rounds count per target.
    public var number: Int
    /// The target built alone, or `nil` for the whole build.
    public var target: String?
    /// Units excluded whole after this round, sorted.
    public var excluded: [String]
    /// E145: tests left out of a unit that is otherwise kept, by file, then test.
    public var leftOut: [LeftOutTest]
    /// Distinct diagnostics the round's build reported in those units and tests.
    public var diagnostics: Int

    public init(number: Int, target: String?, excluded: [String], diagnostics: Int, leftOut: [LeftOutTest] = []) {
        self.number = number
        self.target = target
        self.excluded = excluded.sorted()
        self.leftOut = leftOut.sorted(by: LeftOutTest.precedes)
        self.diagnostics = diagnostics
    }
}
