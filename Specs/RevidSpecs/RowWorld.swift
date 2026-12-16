import Gherkin
import RevidCore
import RevidSwiftProfile

/// One test's row of the behaviour matrix, as a scenario describes it, and what the findings engine
/// says about it (FI-1, §7.7).
struct RowWorld {
    /// What the row's test has to do with the pull request's changed code (WL-1).
    enum Link {
        /// It names a changed hunk, and no other test does.
        case onlyThisTest
        /// It names a changed hunk that another new test names too, and that one fails without the change.
        case anotherDemonstrates
    }

    private static let hunk = HunkID(path: "Sources/Ledger/Ledger.swift", start: 1, end: 5)

    var changeClass: ChangeClass?
    var direction: AssertionDirection?
    var framework = "swift-testing"
    var hasRandomInputs = false
    var tier = Tier.two
    var link: Link?
    /// The revisions whose own code does not build: the base (EX-13) or the head (E100).
    var buildFailed: Set<Revision> = []
    private(set) var cells: [Arm: Outcome] = [:]
    private(set) var verdict: RowVerdict?

    private static func key(_ name: String) -> TestKey {
        TestKey(module: "LedgerTests", suitePath: [], name: name)
    }

    /// The finding `rule` leaves, at the level the table gives it.
    private static func finding(_ rule: RuleID, in table: RuleTable) throws -> Finding {
        guard let spec = table.spec(rule) else {
            throw StepFailure("The rule table has no \(rule.rawValue).")
        }
        return Finding(
            rule: rule, level: spec.level, title: spec.text.title, whyFlagged: spec.text.whyFlagged,
            whyBenign: spec.text.whyBenign
        )
    }

    /// `And its cells are ...`: `outcome` in `arm`, both as the report writes them.
    mutating func setCell(_ name: String, _ outcome: String) throws {
        guard let arm = Arm(rawValue: name) else {
            throw StepFailure("\"\(name)\" is no cell. The cells are R00, R01, R10 and R11.")
        }
        try expect(cells[arm] == nil, "The scenario gives \(arm.rawValue) twice.")
        cells[arm] = try OutcomeText.outcome(outcome)
    }

    /// `When the row is judged`: the findings engine, with the rule table and the channels' capabilities
    /// `revid pr` uses.
    mutating func judge() throws {
        let row = try matrixRow()
        let engine = FindingsEngine(table: try RuleTable.standard(), context: context(for: row))
        let others = link == .anotherDemonstrates ? [Self.demonstratingRow] : []
        let judged = engine.evaluate([row] + others).rows
        verdict = judged.first { $0.key == row.key }?.verdict
    }

    /// `When a row matches both ...`: FI-1's choice among the findings of rules that all matched.
    mutating func pickPrimary(among rules: [String]) throws {
        let table = try RuleTable.standard()
        let findings = try rules.map { try Self.finding(Self.rule($0), in: table) }
        verdict = RowVerdict(findings: findings, primary: PrimarySelector.select(findings, stoppedLevels: []))
    }

    func requireVerdict() throws -> RowVerdict {
        guard let verdict else {
            throw StepFailure("Nothing was judged yet: a When step comes before this.")
        }
        return verdict
    }

    static func rule(_ text: String) throws -> RuleID {
        guard let rule = RuleID(rawValue: text) else {
            throw StepFailure("\"\(text)\" is no rule of the table.")
        }
        return rule
    }

    // MARK: - The engine's input

    /// The row the scenario describes. It must give every cell its class reads at its tier, and no other:
    /// a cell left out would be judged as one that did not run, and the scenario would not say so.
    private func matrixRow() throws -> MatrixRow {
        guard let changeClass else {
            throw StepFailure("No test yet: a scenario starts with a step such as \"Given an unchanged test\".")
        }
        try expect(
            (changeClass == .modifiedAssertive) == (direction != nil),
            "The edit to a test's assertions is said for a modified-assertive test, and for no other."
        )
        let read = ClassReads.readSet(changeClass).filter(tier.arms.contains)
        try expect(
            Set(read) == Set(cells.keys),
            "At tier \(tier.rawValue) a \(changeClass.rawValue) test's row reads \(Self.list(read)), and the scenario "
                + "gives \(Self.list(cells.keys.sorted()))."
        )
        for arm in read where buildFailed.contains(arm.production) {
            try expect(
                cells[arm] == .dncTarget, "\(arm.rawValue) needs the build that failed, so its cell is DNC(target)."
            )
        }
        return Self.row(
            "total()", changeClass, cells, framework: framework,
            facts: RowFacts(direction: direction, flags: hasRandomInputs ? [.randomisedInputs] : [])
        )
    }

    private static func list(_ arms: [Arm]) -> String {
        arms.isEmpty ? "none" : arms.map(\.rawValue).joined(separator: ", ")
    }

    /// A new test that fails at an assertion without the change and passes with it: N1.
    private static var demonstratingRow: MatrixRow {
        row("other()", .new, [.r01: .fail(site: .assertion), .r11: .pass], framework: "swift-testing")
    }

    private static func row(
        _ name: String,
        _ changeClass: ChangeClass,
        _ cells: [Arm: Outcome],
        framework: String,
        facts: RowFacts = RowFacts()
    ) -> MatrixRow {
        let key = key(name)
        return MatrixRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: [.dropped, .silenced].contains(changeClass) ? nil : key,
            changeClass: changeClass,
            framework: framework,
            file: "Tests/LedgerTests/LedgerTests.swift",
            cells: Arm.allCases.map { ArmCell(arm: $0, cell: CellResult(outcome: cells[$0] ?? .notMeaningful)) },
            facts: facts
        )
    }

    /// A hybrid uses its production revision's workspace, so `revid pr` gives it that build's failure too.
    private func context(for row: MatrixRow) -> FindingsContext {
        let arms = tier.arms.map { arm in
            ArmResult(arm: arm, status: buildFailed.contains(arm.production) ? .buildFailed : .ran)
        }
        var context = FindingsContext(
            tier: tier, arms: arms, capabilities: SwiftChannelCapabilities.byFramework(),
            baseBroken: buildFailed.contains(.base) ? MatrixBuilder(tier: tier, arms: arms).baseBroken([row]) : nil
        )
        if link != nil {
            context.linkage = linkage(of: row)
        }
        return context
    }

    private func linkage(of row: MatrixRow) -> LinkageReport {
        let links = [HunkLink(hunk: Self.hunk, via: .static, sides: [.head], symbols: ["total"])]
        let span = LineSpan(start: Self.hunk.start, end: Self.hunk.end)
        return LinkageReport(
            state: .built,
            hunks: [
                ProductionHunk(
                    id: Self.hunk, path: Self.hunk.path, module: "Ledger", change: .modified,
                    spans: HunkSpans(preImage: span, postImage: span)
                ),
            ],
            rows: [RowHunkLinks(key: row.key, links: links)]
                + (link == .anotherDemonstrates ? [RowHunkLinks(key: Self.demonstratingRow.key, links: links)] : [])
        )
    }
}
