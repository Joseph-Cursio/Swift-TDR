/// E126: the tests that fail on the new code, whatever their class, finding or level. FI-10's k counts what the code
/// changed, so a test that new test data or a new helper broke is in no other line of the headline.
public struct HeadFailures: Hashable, Sendable, Codable {
    /// Every test that fails at head.
    public var total: Int
    /// Those that didn't fail at the base, in the table's order (RP-3): what the pull request brings.
    public var new: [TestKey]

    public init(total: Int = 0, new: [TestKey] = []) {
        self.total = total
        self.new = new
    }

    /// Those that failed at the base too.
    public var before: Int {
        total - new.count
    }

    /// `arms` give what a test that the pull request silences did at head: its row has no R11 cell (§6.6), but a marker
    /// such as `withKnownIssue` or a condition can let it run and fail all the same.
    init(_ rows: [MatrixRow], arms: [ArmResult]) {
        let headRun = arms.first { $0.arm == .r11 && $0.status == .ran }?.tests ?? []
        let failing = rows.filter { row in
            guard row.changeClass == .silenced, let test = row.declaration(in: .r11) else {
                return Self.fails(row, in: .r11)
            }
            return MatrixBuilder.reading(for: test, in: headRun)?.cell.map { Self.isFailure($0.outcome) } ?? false
        }
        total = failing.count
        new = failing.filter { !Self.fails($0, in: .r00) }.sorted(by: FindingTableRenderer.precedes).map(\.key)
    }

    /// Whether `arm`'s own run failed the test: the full run's cell when a selection run judges the row (EX-6), as B1
    /// reads it. A test that failed in only some of its repeats is flaky, and doesn't count.
    static func fails(_ row: MatrixRow, in arm: Arm) -> Bool {
        guard let armCell = row.cells.first(where: { $0.arm == arm }),
              armCell.cell.outcome.group != .indeterminate else {
            return false
        }
        return isFailure((armCell.fullRunCell ?? armCell.cell).outcome)
    }

    /// Red, or XPASS: a cell reads so only when the runner failed the test because its known issue didn't happen.
    private static func isFailure(_ outcome: Outcome) -> Bool {
        outcome.group == .red || outcome == .xpass
    }
}
