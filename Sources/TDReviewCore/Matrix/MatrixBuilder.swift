/// Joins the classification with the arms' runs into matrix rows (§6.6, EX-1, EX-6, EX-13, FI-10).
public struct MatrixBuilder: Sendable {
    /// EX-13: more than this share of red R00 cells makes the base broken.
    public static let brokenBaseShare = 0.2

    public var tier: Tier
    public var arms: [Arm: ArmResult]
    /// Frameworks whose channel cannot tell a pass from a skip or an expected failure: their
    /// held rows read "passed-or-skipped" (FI-10).
    public var lossyFrameworks: Set<String>
    /// EX-13: B1 decided once from the arms' first runs (``decidingBaseBroken(_:)``), so the
    /// hybrids' selection runs and EX-5 repeats cannot change it afterwards.
    private var decidedBaseBroken: String??

    public init(tier: Tier, arms: [ArmResult], lossyFrameworks: Set<String> = []) {
        self.tier = tier
        self.arms = Dictionary(arms.map { ($0.arm, $0) }) { first, _ in first }
        self.lossyFrameworks = lossyFrameworks
    }

    /// This builder with B1 fixed to `reason` (`nil`: the base is not broken).
    public func decidingBaseBroken(_ reason: String?) -> Self {
        var fixed = self
        fixed.decidedBaseBroken = .some(reason)
        return fixed
    }

    /// §6.6: which arms a class is meaningful in. The rest read `·`. Expectation-rerecorded
    /// rows are treated as Modified-assertive (§6.4).
    public static func meaningful(_ changeClass: ChangeClass, in arm: Arm) -> Bool {
        switch arm {
        case .r00:
            changeClass != .new

        case .r11:
            ![.dropped, .silenced].contains(changeClass)

        case .r01:
            [
                .supportAffected, .modifiedStructural, .modifiedAssertive, .modifiedInput,
                .expectationRerecorded, .new,
            ].contains(changeClass)

        case .r10:
            changeClass != .new && changeClass != .unchanged
        }
    }

    /// The matrix rows. Under B1 no row changes outcome: every row it affects is
    /// Indeterminate(base broken) (EX-13).
    public func rows(for classification: ClassificationResult) -> [MatrixRow] {
        let baseCounts = DeclarationCounts(classification.rows.compactMap(\.baseKey))
        let headCounts = DeclarationCounts(classification.rows.compactMap(\.headKey))
        let rows = classification.rows.map { classified in
            let baseTest = baseCounts.declaration(classified.baseKey, span: classified.baseSpan)
            let headTest = headCounts.declaration(classified.headKey, span: classified.headSpan)
            let cells = Arm.allCases.map { arm in
                armCell(for: classified.changeClass, test: arm.tests == .base ? baseTest : headTest, in: arm)
            }
            var row = MatrixRow(
                key: classified.key,
                baseKey: classified.baseKey,
                headKey: classified.headKey,
                changeClass: classified.changeClass,
                framework: classified.framework,
                file: classified.file,
                cells: cells,
                facts: RowFacts(classified),
                match: classified.match,
                caseDelta: classified.caseDelta,
                baseTest: baseTest,
                headTest: headTest
            )
            row.changesOutcome = Self.changesOutcome(row, tier: tier)
            row.selectionDependent = cells.contains { armCell in
                armCell.fullRunCell.map { $0.outcome.readsDifferently(from: armCell.cell.outcome) } ?? false
            }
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

    /// FI-10 membership: some pair of the row's class (``ComparisonPairs``) has two determinate cells that
    /// differ: P or R, where a known issue that reads as a pass is P (E127). A Modified row counts once however
    /// many differ.
    public static func changesOutcome(_ row: MatrixRow, tier: Tier) -> Bool {
        !differingPairs(row, tier: tier).isEmpty
    }

    static func differingPairs(_ row: MatrixRow, tier: Tier) -> [ArmPair] {
        ComparisonPairs.pairs(for: row.changeClass, tier: tier).filter { pair in
            guard let old = row.comparedSymbol(pair.old), let new = row.comparedSymbol(pair.new) else {
                return false
            }
            return old != new
        }
    }

    /// RP-2 items 1, 2 and 4; E100's head line; E153's.
    public func headline(_ rows: [MatrixRow]) -> MatrixHeadline {
        let broken = baseBroken(rows)
        let headBroken = headBuildFailure
        let nothingCompared = NothingCompared(rows: rows, arms: sortedArms, tier: tier)
        let isCounted = broken == nil && headBroken == nil && nothingCompared == nil
        let held = rows.filter { row in
            [.unchanged, .supportAffected].contains(row.changeClass)
                && row.outcome(.r00)?.ruleSymbol == "P" && row.outcome(.r11)?.ruleSymbol == "P"
        }
        return MatrixHeadline(
            baseBroken: broken,
            changed: isCounted ? rows.count(where: \.changesOutcome) : nil,
            total: rows.count,
            held: held.count,
            heldPassedOrSkipped: held.count { lossyFrameworks.contains($0.framework) },
            headBroken: headBroken,
            nothingCompared: nothingCompared
        )
    }

    /// E100: R11's own build failed, read from the arms.
    public var headBuildFailure: HeadBuildFailure? {
        HeadBuildFailure(sortedArms)
    }

    private var sortedArms: [ArmResult] {
        arms.values.sorted { $0.arm < $1.arm }
    }

    /// EX-13: the base build failed or needed compile repair, or more than
    /// ``brokenBaseShare`` of the R00 cells that ran are red.
    public func baseBroken(_ rows: [MatrixRow]) -> String? {
        if let decidedBaseBroken {
            return decidedBaseBroken
        }
        if arms[.r00]?.status == .buildFailed {
            return "the base does not build"
        }
        if let repair = arms[.r00]?.repair, repair.repaired {
            let tests = repair.leftOut.isEmpty ? "" : "\(repair.leftOut.count) test(s) left out, "
            return "the base tests needed compile repair (EX-4): \(tests)\(repair.excluded.count) file(s) excluded, "
                + "\(repair.failedTargets.count) target(s) not loaded"
        }
        // R00's own run: a selection cell's full-run counterpart when it has one.
        let outcomes = rows.compactMap { row -> Outcome? in
            let armCell = row.cells.first { $0.arm == .r00 }
            return (armCell?.fullRunCell ?? armCell?.cell)?.outcome
        }
        let ran = outcomes.filter { $0.isBehavioural || $0 == .xfail }
        let red = ran.count { $0.group == .red }
        guard !ran.isEmpty, Double(red) / Double(ran.count) > Self.brokenBaseShare else {
            return nil
        }
        let percent = Int((Self.brokenBaseShare * 100).rounded())
        return "\(red) of \(ran.count) tests are red on the base (more than \(percent)%)"
    }

    /// EX-5: the cells to rerun. (a) Both cells of every FI-10 pair that differs. (b) Where a
    /// behavioural hybrid cell sits with a behavioural red meaningful cell, the hybrid cells
    /// and their EX-6 partners. (c) R00 and R11 where S6 compares them (E144). P→P on both sides is
    /// never rerun; nothing is under B1, or when the head build failed (E100): no new-code cell can be
    /// compared then.
    public func repeatRequests(_ rows: [MatrixRow]) -> [RepeatRequest] {
        guard baseBroken(rows) == nil, headBuildFailure == nil else {
            return []
        }
        return rows.compactMap { row in
            var wanted = Set(Self.differingPairs(row, tier: tier).flatMap { [$0.old, $0.new] })
            if Self.isRedBesideOldSupport(row) {
                wanted.formUnion([.r00, .r11])
            }
            let behavioural = tier.arms.filter { arm in
                Self.meaningful(row.changeClass, in: arm) && row.comparedSymbol(arm) != nil
            }
            let hybrids = behavioural.filter(\.isHybrid)
            if !hybrids.isEmpty, behavioural.contains(where: { row.outcome($0)?.group == .red }) {
                for hybrid in hybrids {
                    wanted.insert(hybrid)
                    if let partner = ComparisonPairs.partner(of: hybrid),
                       row.comparedSymbol(partner) != nil {
                        wanted.insert(partner)
                    }
                }
            }
            return wanted.isEmpty ? nil : RepeatRequest(row: row.identity, arms: Array(wanted))
        }
    }

    /// S6's cells (E144): no pair of FI-10 compares R00 with R11 on a Support-affected row, and with R10 not compiling
    /// the finding rests on them.
    private static func isRedBesideOldSupport(_ row: MatrixRow) -> Bool {
        row.changeClass == .supportAffected && row.outcome(.r10) == .dncUnit
            && row.comparedSymbol(.r00) == "P" && row.comparedSymbol(.r11) == "R"
    }

    /// `arm`'s cell for `test`, the row's test in its tree (`nil`: the tree does not have it).
    private func armCell(for changeClass: ChangeClass, test: TestDeclaration?, in arm: Arm) -> ArmCell {
        guard tier.arms.contains(arm), Self.meaningful(changeClass, in: arm) else {
            let absent = test == nil && tier.arms.contains(arm)
            return ArmCell(arm: arm, cell: CellResult(outcome: absent ? .absent : .notMeaningful))
        }
        guard let test else {
            return ArmCell(arm: arm, cell: CellResult(outcome: .absent))
        }
        guard let result = arms[arm] else {
            return ArmCell(arm: arm, cell: CellResult(outcome: .notMeaningful))
        }
        switch result.status {
        case .infra:
            return ArmCell(arm: arm, cell: CellResult(outcome: .infra(raw: result.statusDetail)))

        case .harnessIncompatible:
            let reason = result.statusDetail ?? "the hybrid workspace cannot be built"
            return ArmCell(arm: arm, cell: CellResult(outcome: .harnessIncompatible(reason: reason)))

        case .notRun:
            return ArmCell(arm: arm, cell: CellResult(outcome: .notMeaningful))

        case .buildFailed:
            // NO-2, E93: a DNC cell's evidence is the build's diagnostics; the arm's bounded build log
            // is stated once, on the arm (RP-5's `build_log`), not copied into every row.
            let cell = Self.reading(for: test, in: result.tests)?.cell
                ?? CellResult(outcome: .dncTarget, issues: result.buildDiagnostics)
            return ArmCell(arm: arm, cell: cell)

        case .ran:
            return ranCell(for: changeClass, test: test, result: result, arm: arm)
        }
    }

    /// EX-6: a pure arm's cell for a row its hybrid partner ran comes from the selection run;
    /// the full run's cell is kept beside it when the two read differently. Rows can share a key, so a row
    /// whose class the hybrid does not run keeps its full run's cell whatever its key's other row did (E119).
    private func ranCell(for changeClass: ChangeClass, test: TestDeclaration, result: ArmResult, arm: Arm) -> ArmCell {
        let full = Self.cell(for: test, in: result.tests)
        guard !arm.isHybrid, let selection = result.selection, selection.contains(test.key),
              selection.isFull || Self.meaningful(changeClass, in: selection.hybrid),
              let hybrid = arms[selection.hybrid], tier.arms.contains(selection.hybrid),
              hybrid.status == .ran else {
            return ArmCell(arm: arm, cell: full ?? CellResult(outcome: .notRun))
        }
        let selected = Self.cell(for: test, in: result.selectionTests) ?? CellResult(outcome: .notRun)
        let differs = full.map { $0.outcome != selected.outcome } ?? false
        return ArmCell(arm: arm, cell: selected, run: .selection, fullRunCell: differs ? full : nil)
    }

    /// The cell of `test`'s result: UNATTRIBUTED when the run reported it without an outcome.
    private static func cell(for test: TestDeclaration, in tests: [TestRunResult]) -> CellResult? {
        reading(for: test, in: tests).map { $0.cell ?? CellResult(outcome: .unattributed) }
    }
}
