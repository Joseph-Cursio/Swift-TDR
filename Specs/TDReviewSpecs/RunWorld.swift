import Gherkin
import TDReviewCore
import TDReviewSwiftProfile

/// A whole run as a scenario describes it: the changed files, every test's cells and the crashes no rerun
/// reproduced. The rules about a run judge it (E47).
struct RunWorld: JudgedRun {
    /// The columns `Given the tests are:` can have.
    enum TestColumn: String, CaseIterable {
        case test
        case baseTest = "test at base"
        case changeClass = "class"
        case framework
        case r00 = "R00"
        case r10 = "R10"
        case r01 = "R01"
        case r11 = "R11"
    }

    /// The columns `Given the modules each test target uses are:` has.
    enum ModuleColumn: String, CaseIterable {
        case target = "test target"
        case modules
    }

    /// What each test names isn't given, so the provenance says nothing of it.
    let linkage: LinkageReport? = nil
    private var tier = Tier.two
    /// The revisions whose own code does not build: the base (EX-13) or the head (E100).
    var buildFailed: Set<Revision> = []
    private var changedPaths: [ChangedPath] = []
    private var rows: [MatrixRow] = []
    private var crashes: [Arm: [UnreproducedCrash]] = [:]
    private var moduleReach: ModuleReach?
    /// The manifest can't be read without running it, so no test target's modules are known (D19).
    private var hasUnreadableTargets = false
    private var laterRuns: LaterRuns?
    private var repeats: [RepeatRequest] = []
    private var judged: FindingsOutcome?
    private var baseBroken: String?

    /// `Given the run is at tier ...`. The tests' cells are checked against the tier, so it comes before them.
    mutating func setTier(_ tier: Tier) throws {
        try expect(rows.isEmpty, "Say which tier the run is at before its tests: it decides which cells they have.")
        self.tier = tier
    }

    /// `Given the pull request changes ...`: the file's class by SwiftPM's conventions (IN-6).
    mutating func change(_ path: String) throws {
        try expect(!changedPaths.contains { $0.path == path }, "The scenario changes \(path) twice.")
        let (pathClass, testModule) = SwiftPathClassifier.classify(path)
        let directories = path.split(separator: "/").map(String.init)
        try expect(
            pathClass != .production || (directories.first == "Sources" && directories.count > 2),
            "Production code is under Sources/<module>, so \(path) has no module."
        )
        let module = pathClass == .production ? directories[1] : testModule
        changedPaths.append(ChangedPath(path: path, change: .modified, pathClass: pathClass, module: module))
    }

    /// `Given the tests are:`: one row of cells each, all the tier's arms having run.
    mutating func setTests(_ dataTable: DataTable) throws {
        try expect(rows.isEmpty, "The scenario gives its tests twice.")
        let table = try StepTable<TestColumn>(dataTable, first: .test)
        for row in table.rows {
            try addTest(Dictionary(uniqueKeysWithValues: zip(table.columns, row)))
        }
    }

    private mutating func addTest(_ text: [TestColumn: String]) throws {
        let key = try Self.key(text[.test] ?? "")
        try expect(!rows.contains { $0.key == key }, "The table has \(key.description) twice.")
        let changeClass = try RowWorld.changeClass(text[.changeClass] ?? "")
        try expect(
            changeClass != .modifiedAssertive,
            "No rule about a run reads how a test's assertions changed, so the test can be modified-structural."
        )
        var cells: [Arm: Outcome] = [:]
        for arm in Arm.allCases {
            if let outcome = TestColumn(rawValue: arm.rawValue).flatMap({ text[$0] }), !outcome.isEmpty {
                cells[arm] = try OutcomeText.outcome(outcome)
            }
        }
        // Whether the base is broken, so that only tier 0's cells are read, takes every test: `judge` checks that.
        if (try? RowWorld.checkCells(cells, of: changeClass, at: .zero)) == nil {
            try RowWorld.checkCells(cells, of: changeClass, at: tier)
        }
        var row = RowWorld.row(key, changeClass, cells, framework: try Self.framework(text[.framework], of: key))
        if let baseName = text[.baseTest], !baseName.isEmpty {
            try expect(
                row.baseKey != nil && row.headKey != nil,
                "A \(changeClass.rawValue) test is in one revision only, so it wasn't renamed."
            )
            row.baseKey = try Self.key(baseName)
        }
        row.changesOutcome = MatrixBuilder.changesOutcome(row, tier: tier)
        rows.append(row)
    }

    /// `Given the runs after the first give:`.
    mutating func setLaterRuns(_ dataTable: DataTable) throws {
        try expect(laterRuns == nil, "The scenario gives the later runs twice.")
        laterRuns = try LaterRuns(dataTable)
    }

    /// `Given the modules each test target uses are:`.
    mutating func setModules(_ dataTable: DataTable) throws {
        try expect(moduleReach == nil, "The scenario gives the targets' modules twice.")
        let table = try StepTable<ModuleColumn>(dataTable, first: .target)
        var reach: [String: [String]] = [:]
        for row in table.rows {
            try expect(reach[row[0]] == nil, "The table has \(row[0]) twice.")
            reach[row[0]] = row[1].split(separator: ",").map { String($0.drop { $0 == " " }) }
        }
        moduleReach = ModuleReach(reach: reach)
    }

    mutating func setTargetsUnreadable() {
        hasUnreadableTargets = true
    }

    /// `Given a test process of ... crashed ...`: what EX-9's reruns record when none of `running` crashes alone.
    mutating func crash(in name: String, running: [String]) throws {
        let arm = try Self.arm(name)
        let keys = try running.map(Self.key)
        for key in keys {
            try expect(
                rows.first { $0.key == key }?.outcome(arm) == .unattributed,
                "\(key.description) ran when a process crashed and doesn't crash alone, so its \(name) is UNATTRIBUTED."
            )
        }
        let tests = keys.map { PlacedTest(key: $0) }
        crashes[arm, default: []].append(UnreproducedCrash(processes: 1, suspects: tests, rerunAlone: tests))
    }

    /// `When the run is judged`: the findings engine, with the rule table and the channels' capabilities
    /// `td-review pr` uses, and the tests the configuration lists as known flaky (CF-2).
    mutating func judge(knownFlaky: [String]) throws {
        try expect(!changedPaths.isEmpty, "No change yet: say first which files the pull request changes.")
        try expect(!rows.isEmpty, "No tests yet: a run has some.")
        try checkModules()
        var arms = try armResults()
        // The base is judged on the first runs, before any test is run again (E30).
        let builder = MatrixBuilder(tier: tier, arms: arms)
        baseBroken = builder.baseBroken(rows)
        arms = RowWorld.arms(arms, baseBroken: baseBroken)
        for row in rows {
            let cells = row.cells.filter { $0.cell.outcome != .notMeaningful }.map { ($0.arm, $0.cell.outcome) }
            try RowWorld.checkCells(
                Dictionary(uniqueKeysWithValues: cells), of: row.changeClass, at: tier, baseBroken: baseBroken != nil
            )
        }
        for arm in crashes.keys.sorted() {
            try RunChecks.ranTests(arm, in: arms, rows: rows)
        }
        try RunChecks.flakyCells(rows, isRunAgain: baseBroken == nil && !buildFailed.contains(.head))
        repeats = builder.repeatRequests(rows)
        let joined = try (laterRuns ?? LaterRuns()).joined(to: rows, requests: repeats, tier: tier)
        var context = FindingsContext(
            tier: tier, arms: arms, capabilities: SwiftChannelCapabilities.byFramework(), baseBroken: baseBroken
        )
        context.knownFlaky = knownFlaky
        context.changedPaths = changedPaths
        context.linkage = LinkageReport(state: .built, hunks: hunks, moduleReach: moduleReach)
        judged = FindingsEngine(table: try RuleTable.standard(), context: context).evaluate(joined)
    }

    /// Every test TD-Review runs again, in the order the scenario gives them, with the cells it runs again.
    func requireRepeats() throws -> [RepeatRequest] {
        _ = try requireJudged()
        try expect(
            !rows.contains { row in row.cells.contains { $0.cell.outcome.group == .indeterminate } },
            "A FLAKY cell was run again already: give its first result, and the later ones in their own table."
        )
        return repeats
    }

    /// `When the pull request is judged`: the tier. What else these steps say of a run comes from the pull request's
    /// own files then, so it fails instead of being ignored.
    func requireTierAlone() throws -> Tier {
        try expect(
            changedPaths.isEmpty && rows.isEmpty && crashes.isEmpty && laterRuns == nil && moduleReach == nil
                && !hasUnreadableTargets,
            "A pull request with files of its own is judged by them, so leave out the steps that describe a run."
        )
        return tier
    }

    func requireReport() throws -> FindingsReport {
        try requireJudged().report
    }

    /// Every test with its verdict, in the order the scenario gives them.
    func requireVerdicts() throws -> [(test: TestKey, verdict: RowVerdict)] {
        try requireJudged().rows.map { row in
            guard let verdict = row.verdict else {
                throw StepFailure("\(row.key.description) has no verdict.")
            }
            return (row.key, verdict)
        }
    }

    /// The lines the report opens with (RP-2).
    func requireHeadline() throws -> [String] {
        HeadlineRenderer.lines(try requireReport(), baseBroken: baseBroken)
    }

    private func requireJudged() throws -> FindingsOutcome {
        guard let judged else {
            throw StepFailure("Nothing was judged yet: a When step comes before this.")
        }
        return judged
    }

    /// A finding can rest on the modules a test target uses, so a scenario it could rest on says what they are.
    private func checkModules() throws {
        try expect(
            moduleReach == nil || !hasUnreadableTargets,
            "The modules each test target uses are read from the targets, which the scenario says can't be read."
        )
        if let moduleReach {
            for module in Set(rows.map(\.key.module)).sorted() {
                try expect(
                    moduleReach.modules(reachedBy: module) != nil, "The scenario doesn't say what \(module) uses."
                )
            }
        }
        try expect(
            moduleReach != nil || hasUnreadableTargets || hunks.isEmpty || !rows.contains(where: \.changesOutcome),
            "Production code and a test's outcome changed: say which modules each test target uses."
        )
    }

    /// The tier's arms, all of which ran but those whose build failed. The error is in the first production file the
    /// pull request changes, if it changes one.
    private func armResults() throws -> [ArmResult] {
        for row in rows {
            for arm in tier.arms where buildFailed.contains(arm.production) {
                try expect(
                    [nil, .dncTarget, .notMeaningful].contains(row.outcome(arm)),
                    "\(arm.rawValue) needs the build that failed, so its cell is DNC(target)."
                )
            }
        }
        if !buildFailed.contains(.base) {
            try RunChecks.baseCompiles(rows)
        }
        try RunChecks.brokenBuilds(buildFailed.count, changedPaths: changedPaths)
        let detail = changedPaths.first { $0.pathClass == .production }.map { "\($0.path) does not build" }
            ?? "the workspace did not build after repair"
        return tier.arms.map { arm in
            guard buildFailed.contains(arm.production) else {
                return ArmResult(arm: arm, status: .ran, unreproducedCrashes: crashes[arm] ?? [])
            }
            return ArmResult(arm: arm, status: .buildFailed, statusDetail: detail)
        }
    }

    /// One changed hunk for each changed production file.
    private var hunks: [ProductionHunk] {
        changedPaths.filter { $0.pathClass == .production }.map { file in
            let span = LineSpan(start: 1, end: 5)
            return ProductionHunk(
                id: HunkID(path: file.path, start: span.start, end: span.end), path: file.path, module: file.module,
                change: file.change, spans: HunkSpans(preImage: span, postImage: span)
            )
        }
    }

    /// `LedgerTests/total()`, or `LedgerTests.BalanceTests/total()` in a suite, as the report prints a test.
    static func key(_ text: String) throws -> TestKey {
        let parts = text.split(separator: "/", maxSplits: 1).map(String.init)
        try expect(
            parts.count == 2, "\"\(text)\" is no test. Write its target and name, such as LedgerTests/total()."
        )
        let types = parts[0].split(separator: ".").map(String.init)
        return TestKey(module: types[0], suitePath: Array(types.dropFirst()), name: parts[1])
    }

    static func arm(_ name: String) throws -> Arm {
        guard let arm = Arm(rawValue: name) else {
            throw StepFailure("\"\(name)\" is no arm. The arms are R00, R01, R10 and R11.")
        }
        return arm
    }

    /// The framework `text` names, Swift Testing without one. Every XCTest test is a method of a class.
    private static func framework(_ text: String?, of key: TestKey) throws -> String {
        guard let text, !text.isEmpty else { return "swift-testing" }
        let known = SwiftChannelCapabilities.byFramework().map(\.framework)
        try expect(
            known.contains(text), "\"\(text)\" is no framework. The frameworks are \(known.joined(separator: ", "))."
        )
        try expect(
            text != "xctest" || !key.suitePath.isEmpty,
            "An XCTest test is in a class, so \(key.description) needs one: LedgerTests.LedgerTests/testTotal."
        )
        return text
    }
}
