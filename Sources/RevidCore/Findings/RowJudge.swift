/// One row's findings and primary (FI-1, FI-2, E37, E38): evaluates its rules, records the
/// matches, the gate finding, B1 and Z1, then picks the primary.
public struct RowJudge: Sendable {
    public var table: RuleTable
    public var context: FindingsContext

    public init(table: RuleTable, context: FindingsContext) {
        self.table = table
        self.context = context
    }

    /// The evaluator's input for `row`.
    public func rowContext(_ row: MatrixRow, cross: CrossRowFacts) -> RowContext {
        let cellContext = context.cellContext(for: row.framework)
        var views: [Arm: CellView] = [:]
        for arm in ClassReads.readSet(row.changeClass) {
            views[arm] = CellView.make(row.cells.first { $0.arm == arm }, arm: arm, context: cellContext)
        }
        return RowContext(
            row: row, views: views, satisfied: context.satisfied(for: row), cross: cross,
            baseBroken: context.baseBroken != nil
        )
    }

    public func evaluation(_ row: MatrixRow, cross: CrossRowFacts) -> RowEvaluation {
        RowEvaluator.evaluate(table.resolved(for: row.changeClass), context: rowContext(row, cross: cross))
    }

    public func verdict(_ row: MatrixRow, cross: CrossRowFacts) -> RowVerdict {
        let read = rowContext(row, cross: cross)
        let evaluation = RowEvaluator.evaluate(table.resolved(for: row.changeClass), context: read)
        let links = context.linkage.links(of: row.identity, changeClass: row.changeClass)
        let builder = FindingBuilder(
            context: read, flags: context.flags(for: row.framework), whereToLook: whereToLook(row, links: links)
        )
        var findings = evaluation.matched.map(builder.make)
        if let gate = gateFinding(evaluation.stopped) {
            findings.append(gate)
        }
        if let broken = context.baseBroken {
            findings.append(finding(.b01, reason: broken))
        }
        if evaluation.matched.isEmpty, evaluation.stopped.isEmpty, context.baseBroken == nil {
            findings.append(finding(.z01, reason: nil))
        }
        let primary = PrimarySelector.select(
            findings, stoppedLevels: evaluation.stopped.map(\.level), buildFailed: Set(context.headBroken?.arms ?? [])
        )
        var verdict = RowVerdict(findings: findings, primary: primary, links: links, countsInK: countsInK(row))
        verdict.annotations = annotations(read, countsInK: verdict.countsInK)
        return verdict
    }

    /// E41: FI-10's membership after the gate: a differing pair with neither cell
    /// selection-dependent, no broken base and, since E100, no failed head build.
    public func countsInK(_ row: MatrixRow) -> Bool {
        guard row.changesOutcome, context.baseBroken == nil, context.headBroken == nil else {
            return false
        }
        return MatrixBuilder.differingPairs(row, tier: context.tier).contains { pair in
            !Self.selectionDependent(row, pair.old) && !Self.selectionDependent(row, pair.new)
        }
    }

    static func selectionDependent(_ row: MatrixRow, _ arm: Arm) -> Bool {
        guard let armCell = row.cells.first(where: { $0.arm == arm }), let full = armCell.fullRunCell else {
            return false
        }
        return full.outcome.ruleSymbol != armCell.cell.outcome.ruleSymbol
    }

    /// The gate finding: the non-harness cells that stopped rules, in arm order (E37).
    func gateFinding(_ stopped: [StoppedRuleResult]) -> Finding? {
        let cells = stopped.flatMap(\.cells).filter { !$0.isHarness }.sorted()
        guard !cells.isEmpty else {
            return nil
        }
        var unique: [StopCell] = []
        for cell in cells where !unique.contains(where: { $0.text == cell.text }) {
            unique.append(cell)
        }
        let texts = unique.map(\.text)
        var gate = finding(.gate, reason: texts.joined(separator: " · "))
        let stoppedRules = stopped.compactMap { result in
            let arms = result.cells.filter { !$0.isHarness }.map(\.arm)
            return arms.isEmpty ? nil : StoppedRule(rule: result.rule.id, cells: arms)
        }
        gate.stopped = stoppedRules.sorted()
        gate.evidence = unique.map { EvidenceCell(arm: $0.arm, outcome: $0.text) }
        return gate
    }

    /// A finding of a rule decided outside the row pattern: gate, B1, Z1.
    func finding(_ rule: RuleID, reason: String?) -> Finding {
        let text = table.spec(rule)?.text ?? RuleText(
            "Cannot compare", flagged: "A cell the rule reads is not behavioural or not determinate (§6.7)", benign: "—"
        )
        let level = table.spec(rule)?.level ?? .indeterminate
        var made = Finding(
            rule: rule, level: level, title: text.title, whyFlagged: text.whyFlagged, whyBenign: text.whyBenign
        )
        made.reason = reason
        return made
    }

    /// WL-1: the other files of the assertion helpers the test folds and the change edits (E106), first
    /// because no other column names them; the row's hunks; without any, why not; then a Support-affected
    /// row's support files.
    func whereToLook(_ row: MatrixRow, links: [HunkLink]) -> [WhereToLook] {
        var entries: [WhereToLook] = links.map { .hunk($0.hunk, $0.via) }
        if entries.isEmpty {
            entries = context.linkage.state.isBuilt ? [.noChangedSymbolReferenced] : [.linkageNotBuilt]
        }
        if row.changeClass == .supportAffected {
            var files: [String] = []
            for cause in row.facts.supportCauses where !files.contains(cause.path) {
                files.append(cause.path)
            }
            entries += files.map { .supportFile($0) }
        }
        return row.facts.changedHelperFiles.map { .helperFile($0) } + entries
    }

    func annotations(_ context: RowContext, countsInK: Bool) -> [String] {
        var notes: [String] = []
        if countsInK {
            notes.append("unconfirmed (parallel)")
        }
        let row = context.row
        if row.changeClass == .supportAffected, row.facts.isRandomised,
           case .green = context.view(.r00), case .green = context.view(.r10),
           case .red = context.view(.r01), case .green = context.view(.r11) {
            notes.append(Self.s4Excluded)
        }
        return notes.sorted()
    }

    /// E40: a randomised Support-affected row whose cells read S4's pattern.
    public static let s4Excluded = "S4 excluded: randomised inputs, seeds unpinned (§12.6)"
}
