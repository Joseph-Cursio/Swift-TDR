/// Joins the classification with the arms' runs into matrix rows (§6.6, EX-1, EX-13, FI-10).
public struct MatrixBuilder: Sendable {
    /// EX-13: more than this share of red R00 cells makes the base broken.
    public static let brokenBaseShare = 0.2

    public var tier: Tier
    public var arms: [Arm: ArmResult]
    /// Frameworks whose channel cannot tell a pass from a skip or an expected failure: their
    /// held rows read "passed-or-skipped" (FI-10).
    public var lossyFrameworks: Set<String>

    public init(tier: Tier, arms: [ArmResult], lossyFrameworks: Set<String> = []) {
        self.tier = tier
        self.arms = Dictionary(arms.map { ($0.arm, $0) }) { first, _ in first }
        self.lossyFrameworks = lossyFrameworks
    }

    /// §6.6: which arms a class is meaningful in. The rest read `·`.
    public static func meaningful(_ changeClass: ChangeClass, in arm: Arm) -> Bool {
        switch arm {
        case .r00:
            changeClass != .new

        case .r11:
            ![.dropped, .silenced].contains(changeClass)

        case .r01:
            [.supportAffected, .modifiedStructural, .modifiedAssertive, .modifiedInput, .new].contains(changeClass)

        case .r10:
            changeClass != .new && changeClass != .unchanged
        }
    }

    /// The matrix rows. Under B1 no row changes outcome: every row it affects is
    /// Indeterminate(base broken) (EX-13).
    public func rows(for classification: ClassificationResult) -> [MatrixRow] {
        let rows = classification.rows.map { classified in
            let cells = Arm.allCases.map { arm in
                ArmCell(arm: arm, cell: cell(for: classified, in: arm))
            }
            var row = MatrixRow(
                key: classified.key,
                baseKey: classified.baseKey,
                headKey: classified.headKey,
                changeClass: classified.changeClass,
                framework: classified.framework,
                file: classified.file,
                cells: cells
            )
            row.changesOutcome = Self.changesOutcome(row)
            return row
        }
        guard baseBroken(rows) != nil else {
            return rows
        }
        return rows.map { row in
            var gated = row
            gated.changesOutcome = false
            return gated
        }
    }

    /// FI-10 membership for the arms built so far: an Unchanged row whose R00 and R11 cells are
    /// both determinate (P or R) and differ. Other classes compare cells of R01 or R10.
    public static func changesOutcome(_ row: MatrixRow) -> Bool {
        guard row.changeClass == .unchanged,
              let old = row.outcome(.r00), let new = row.outcome(.r11),
              old.isBehavioural, new.isBehavioural else {
            return false
        }
        return old.ruleSymbol != new.ruleSymbol
    }

    /// RP-2 items 1, 2 and 4.
    public func headline(_ rows: [MatrixRow]) -> MatrixHeadline {
        let broken = baseBroken(rows)
        let held = rows.filter { row in
            [.unchanged, .supportAffected].contains(row.changeClass)
                && row.outcome(.r00)?.ruleSymbol == "P" && row.outcome(.r11)?.ruleSymbol == "P"
        }
        return MatrixHeadline(
            baseBroken: broken,
            changed: broken == nil ? rows.count(where: \.changesOutcome) : nil,
            total: rows.count,
            held: held.count,
            heldPassedOrSkipped: held.count { lossyFrameworks.contains($0.framework) }
        )
    }

    /// EX-13: the base build failed, or more than ``brokenBaseShare`` of the R00 cells that ran
    /// are red.
    func baseBroken(_ rows: [MatrixRow]) -> String? {
        if arms[.r00]?.status == .buildFailed {
            return "the base does not build"
        }
        let ran = rows.compactMap { $0.outcome(.r00) }.filter(\.isBehavioural)
        let red = ran.count { $0.group == .red }
        guard !ran.isEmpty, Double(red) / Double(ran.count) > Self.brokenBaseShare else {
            return nil
        }
        let percent = Int((Self.brokenBaseShare * 100).rounded())
        return "\(red) of \(ran.count) tests are red on the base (more than \(percent)%)"
    }

    /// EX-5: the rows whose rule-relevant cells differ, to be rerun.
    public static func rowsToRepeat(_ rows: [MatrixRow]) -> [MatrixRow] {
        rows.filter(\.changesOutcome)
    }

    private func cell(for row: ClassifiedRow, in arm: Arm) -> CellResult {
        guard tier.arms.contains(arm), Self.meaningful(row.changeClass, in: arm) else {
            let absent = (arm.tests == .base ? row.baseKey : row.headKey) == nil && tier.arms.contains(arm)
            return CellResult(outcome: absent ? .absent : .notMeaningful)
        }
        guard let key = arm.tests == .base ? row.baseKey : row.headKey else {
            return CellResult(outcome: .absent)
        }
        guard let result = arms[arm] else {
            return CellResult(outcome: .notMeaningful)
        }
        switch result.status {
        case .buildFailed:
            return CellResult(outcome: .dncTarget, issues: result.buildDiagnostics, log: result.buildLog)

        case .infra:
            return CellResult(outcome: .infra(raw: result.statusDetail))

        case .notRun:
            return CellResult(outcome: .notMeaningful)

        case .ran:
            guard let reading = Self.reading(for: key, in: result.tests) else {
                return CellResult(outcome: .notRun)
            }
            return reading.cell ?? CellResult(outcome: .unattributed)
        }
    }

    /// The run result of the test `key`: matched on module, suite path and name, and on the
    /// file when the key carries a tie-breaker (ID-3, SW-5a).
    public static func reading(for key: TestKey, in tests: [TestRunResult]) -> TestRunResult? {
        var candidates = tests.filter { test in
            test.key.module == key.module && test.key.suitePath == key.suitePath && test.key.name == key.name
        }
        if let file = key.tieBreakerFile {
            candidates = candidates.filter { $0.file == file }
        }
        guard let first = candidates.first else {
            return nil
        }
        let outcomes = Set(candidates.map { $0.cell?.outcome })
        guard outcomes.count > 1 else {
            return first
        }
        // Overloads in one file share the key after tie-breaking: which result is the row's is
        // unknown, so when they disagree the cell says so instead of picking one.
        let cell = CellResult(outcome: .infra(raw: Self.ambiguousKey(candidates.count)))
        return TestRunResult(key: first.key, runnerID: first.runnerID, file: first.file, cell: cell)
    }

    /// The INFRA detail of a key that names several results that disagree (ID-3).
    static func ambiguousKey(_ count: Int) -> String {
        "\(count) tests share this key after tie-breaking and their outcomes differ (ID-3)"
    }
}
