import Gherkin
import TDReviewCore
import TDReviewSwiftProfile

/// One test's row of the behaviour matrix, as a scenario describes it, and what the findings engine
/// says about it (FI-1, §7.7).
struct RowWorld {
    /// What the row's test has to do with the pull request's changed code (WL-1).
    enum Link {
        /// It names a changed hunk, and no other test does.
        case onlyThisTest
        /// It names a changed hunk that another new test names too, and that one fails without the change.
        case anotherDemonstrates
        /// It names a changed hunk that another new test names too, and that one passes without the change.
        case anotherPassesAnyway
        /// It names a changed hunk that two new tests with its body name too, so it is matched with neither (D2).
        case twoCopies
    }

    private static let hunk = HunkID(path: "Sources/Ledger/Ledger.swift", start: 1, end: 5)

    var changeClass: ChangeClass?
    var direction: AssertionDirection?
    var framework = "swift-testing"
    var hasRandomInputs = false
    var tier = Tier.two
    var link: Link?
    /// The R10 compile errors name the changed hunk (X3, E46).
    var hasErrorsNamingHunk = false
    /// The new code no longer has the test's target (SW-9, E155).
    var isTargetRemoved = false
    /// No changed path is production code (E47).
    var isTestOnly = false
    /// The revisions whose own code does not build: the base (EX-13) or the head (E100).
    var buildFailed: Set<Revision> = []
    private(set) var cells: [Arm: Outcome] = [:]
    /// What R00 or R11 is when every test runs, where its run of a selection differs (EX-6).
    private var fullRun: [Arm: Outcome] = [:]
    private var judged: MatrixRow?
    private(set) var verdict: RowVerdict?

    private static func key(_ name: String) -> TestKey {
        TestKey(module: "LedgerTests", suitePath: [], name: name)
    }

    private static func file(of key: TestKey) -> String {
        "Tests/\(key.module)/\(key.module).swift"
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

    /// `And its R11 is PASS when every test runs`: the cell given before is then from the run of the selection the
    /// hybrid with the same tests runs (EX-6).
    mutating func setFullRun(_ name: String, _ outcome: String) throws {
        guard let arm = Arm(rawValue: name),
              let hybrid = Arm.allCases.first(where: { ComparisonPairs.partner(of: $0) == arm }) else {
            throw StepFailure("Only R00 and R11 run every test and then a selection, and \"\(name)\" is neither.")
        }
        guard let selected = cells[arm], cells[hybrid] != nil else {
            throw StepFailure("\(name) runs a selection to compare with \(hybrid.rawValue): give both cells first.")
        }
        let full = try OutcomeText.outcome(outcome)
        try expect(full != selected, "\(name) is \(outcome) in both runs, so the report shows it once.")
        fullRun[arm] = full
    }

    /// `When the row is judged`: the findings engine, with the rule table and the channels' capabilities
    /// `td-review pr` uses.
    mutating func judge() throws {
        let row = try matrixRow()
        let engine = FindingsEngine(table: try RuleTable.standard(), context: context(for: row))
        judged = engine.evaluate([row] + otherRows).rows.first { $0.key == row.key }
        verdict = judged?.verdict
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

    /// The row as the report has it once it is judged.
    func requireRow() throws -> MatrixRow {
        guard let judged else {
            throw StepFailure("Nothing was judged yet: a When step comes before this.")
        }
        return judged
    }

    static func changeClass(_ text: String) throws -> ChangeClass {
        guard let named = ChangeClass(rawValue: text) else {
            let known = ChangeClass.allCases.map(\.rawValue).joined(separator: ", ")
            throw StepFailure("\"\(text)\" is no change class. The classes are \(known).")
        }
        return named
    }

    static func rule(_ text: String) throws -> RuleID {
        guard let rule = RuleID(rawValue: text) else {
            throw StepFailure("\"\(text)\" is no rule of the table.")
        }
        return rule
    }

    // MARK: - The engine's input

    /// The row the scenario describes.
    private func matrixRow() throws -> MatrixRow {
        guard let changeClass else {
            throw StepFailure("No test yet: a scenario starts with a step such as \"Given an unchanged test\".")
        }
        try expect(
            (changeClass == .modifiedAssertive) == (direction != nil),
            "The edit to a test's assertions is said for a modified-assertive test, and for no other."
        )
        try Self.checkCells(cells, of: changeClass, at: tier, baseBroken: buildFailed.contains(.base))
        for arm in cells.keys.sorted() where buildFailed.contains(arm.production) {
            try expect(
                cells[arm] == .dncTarget, "\(arm.rawValue) needs the build that failed, so its cell is DNC(target)."
            )
        }
        try checkLinks(changeClass)
        let copies = link == .twoCopies ? otherRows.map { RowLink(kind: .possibleSplit, target: $0.key) } : []
        var row = Self.row(
            Self.key("total()"), changeClass, cells, framework: framework,
            facts: RowFacts(direction: direction, flags: hasRandomInputs ? [.randomisedInputs] : [], links: copies)
        )
        for index in row.cells.indices {
            if let full = fullRun[row.cells[index].arm] {
                row.cells[index].run = .selection
                row.cells[index].fullRunCell = CellResult(outcome: full)
            }
        }
        return row
    }

    /// What the scenario says of the changed code must be able to hold together.
    private func checkLinks(_ changeClass: ChangeClass) throws {
        try expect(
            !isTestOnly || link == nil, "The pull request changes only tests, so no test names changed code."
        )
        try expect(
            link != .twoCopies || changeClass == .dropped, "Only a dropped test can have new tests with its body (D2)."
        )
        try expect(
            !isTargetRemoved || [.dropped, .silenced].contains(changeClass),
            "A target that was removed leaves only dropped and silenced tests behind."
        )
        guard hasErrorsNamingHunk else { return }
        try expect(link != nil, "\"That code\" is none: say first which tests name the changed code.")
        try expect(
            [.dropped, .silenced].contains(changeClass) && cells[.r10] == .dncUnit,
            "Compile errors are read for a dropped or silenced test whose R10 is DNC(unit)."
        )
    }

    /// A scenario must give every cell a test's class reads at its tier, and no other: a cell left out would be
    /// judged as one that did not run, and the scenario would not say so.
    static func checkCells(
        _ cells: [Arm: Outcome], of changeClass: ChangeClass, at tier: Tier, baseBroken: Bool = false
    ) throws {
        try expect(
            !baseBroken || !cells.keys.contains(where: \.isHybrid),
            "The base is broken, so TD-Review runs neither R01 nor R10 (E30): leave those cells out."
        )
        let read = ClassReads.readSet(changeClass).filter { arm in
            tier.arms.contains(arm) && !(baseBroken && arm.isHybrid)
        }
        try expect(
            Set(read) == Set(cells.keys),
            "At tier \(tier.rawValue) a \(changeClass.rawValue) test's row reads \(list(read)), and the scenario "
                + "gives \(list(cells.keys.sorted()))."
        )
    }

    /// `arms`, with R01 and R10 not run if the base is broken, as `td-review pr` leaves them (E30).
    static func arms(_ arms: [ArmResult], baseBroken: String?) -> [ArmResult] {
        guard let baseBroken else { return arms }
        return arms.map { result in
            guard result.arm.isHybrid else { return result }
            return ArmResult(arm: result.arm, status: .notRun, statusDetail: "base broken (EX-13): \(baseBroken)")
        }
    }

    private static func list(_ arms: [Arm]) -> String {
        arms.isEmpty ? "none" : arms.map(\.rawValue).joined(separator: ", ")
    }

    /// The other tests that name the changed hunk: one that demonstrates the change (N1) or
    /// passes without it (N3), or two copies of a dropped test, which say on each code what it says.
    private var otherRows: [MatrixRow] {
        switch link {
        case .anotherDemonstrates:
            [Self.row(Self.key("other()"), .new, [.r01: .fail(site: .assertion), .r11: .pass])]

        case .anotherPassesAnyway:
            [Self.row(Self.key("other()"), .new, [.r01: .pass, .r11: .pass])]

        case .twoCopies:
            ["first()", "second()"].map { name in
                Self.row(
                    Self.key(name), .new, [.r01: cells[.r00] ?? .notRun, .r11: cells[.r10] ?? .notRun],
                    framework: framework
                )
            }

        case .onlyThisTest, nil:
            []
        }
    }

    /// The matrix row of the test `key`, with no cell where `cells` has none.
    static func row(
        _ key: TestKey,
        _ changeClass: ChangeClass,
        _ cells: [Arm: Outcome],
        framework: String = "swift-testing",
        facts: RowFacts = RowFacts()
    ) -> MatrixRow {
        MatrixRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: [.dropped, .silenced].contains(changeClass) ? nil : key,
            changeClass: changeClass,
            framework: framework,
            file: file(of: key),
            cells: Arm.allCases.map { ArmCell(arm: $0, cell: CellResult(outcome: cells[$0] ?? .notMeaningful)) },
            facts: facts
        )
    }

    /// A hybrid uses its production revision's workspace, so `td-review pr` gives it that build's failure too.
    private func context(for row: MatrixRow) -> FindingsContext {
        let arms = tier.arms.map { arm in
            ArmResult(arm: arm, status: buildFailed.contains(arm.production) ? .buildFailed : .ran)
        }
        let baseBroken = buildFailed.contains(.base) ? MatrixBuilder(tier: tier, arms: arms).baseBroken([row]) : nil
        var context = FindingsContext(
            tier: tier, arms: Self.arms(arms, baseBroken: baseBroken),
            capabilities: SwiftChannelCapabilities.byFramework(), baseBroken: baseBroken
        )
        context.headTestModules = isTargetRemoved ? [] : [row.key.module]
        if isTestOnly {
            context.changedPaths = [
                ChangedPath(path: Self.file(of: row.key), change: .modified, pathClass: .test, module: "LedgerTests"),
            ]
        }
        if link != nil {
            context.linkage = linkage(of: row)
        }
        return context
    }

    private func linkage(of row: MatrixRow) -> LinkageReport {
        let linked = ([row] + otherRows).map { test in
            let side: Revision = test.headKey == nil ? .base : .head
            let names = HunkLink(hunk: Self.hunk, via: .static, sides: [side], symbols: ["total"])
            return RowHunkLinks(key: test.key, links: [names], changeClass: test.changeClass)
        }
        let span = LineSpan(start: Self.hunk.start, end: Self.hunk.end)
        return LinkageReport(
            state: .built,
            hunks: [
                ProductionHunk(
                    id: Self.hunk, path: Self.hunk.path, module: "Ledger", change: .modified,
                    spans: HunkSpans(preImage: span, postImage: span)
                ),
            ],
            rows: linked,
            // `td-review pr` records a removed test that doesn't compile even when its errors name no changed code.
            diagnostics: cells[.r10] == .dncUnit
                ? [RowDiagnosticHunks(key: row.key, hunks: hasErrorsNamingHunk ? [Self.hunk] : [])] : []
        )
    }
}
