import Gherkin
import RevidCore
import RevidSwiftProfile

/// A whole run as a scenario describes it: the changed files, every test's cells and the crashes no rerun
/// reproduced. The rules about a run judge it (E47).
struct RunWorld {
    /// The columns `Given the tests are:` can have.
    enum TestColumn: String, CaseIterable {
        case test
        case baseTest = "test at base"
        case changeClass = "class"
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

    private var changedPaths: [ChangedPath] = []
    private var rows: [MatrixRow] = []
    private var crashes: [Arm: [UnreproducedCrash]] = [:]
    private var moduleReach: ModuleReach?
    /// The manifest can't be read without running it, so no test target's modules are known (D19).
    private var hasUnreadableTargets = false
    private var judged: FindingsOutcome?
    private var baseBroken: String?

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

    /// `Given the tests are:`: one row of cells each, all four arms having run.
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
        try RowWorld.checkCells(cells, of: changeClass, at: .two)
        var row = RowWorld.row(key, changeClass, cells)
        if let baseName = text[.baseTest], !baseName.isEmpty {
            try expect(
                row.baseKey != nil && row.headKey != nil,
                "A \(changeClass.rawValue) test is in one revision only, so it wasn't renamed."
            )
            row.baseKey = try Self.key(baseName)
        }
        row.changesOutcome = MatrixBuilder.changesOutcome(row, tier: .two)
        rows.append(row)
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
        guard let arm = Arm(rawValue: name) else {
            throw StepFailure("\"\(name)\" is no arm. The arms are R00, R01, R10 and R11.")
        }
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
    /// `revid pr` uses, and the tests the configuration lists as known flaky (CF-2).
    mutating func judge(knownFlaky: [String]) throws {
        try expect(!changedPaths.isEmpty, "No change yet: say first which files the pull request changes.")
        try expect(!rows.isEmpty, "No tests yet: a run has some.")
        try checkModules()
        let arms = Arm.allCases.map { ArmResult(arm: $0, status: .ran, unreproducedCrashes: crashes[$0] ?? []) }
        baseBroken = MatrixBuilder(tier: .two, arms: arms).baseBroken(rows)
        var context = FindingsContext(
            tier: .two, arms: arms, capabilities: SwiftChannelCapabilities.byFramework(), baseBroken: baseBroken
        )
        context.knownFlaky = knownFlaky
        context.changedPaths = changedPaths
        context.linkage = LinkageReport(state: .built, hunks: hunks, moduleReach: moduleReach)
        judged = FindingsEngine(table: try RuleTable.standard(), context: context).evaluate(rows)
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

    /// `LedgerTests/total()`, as the report prints a test that is in no suite.
    private static func key(_ text: String) throws -> TestKey {
        let parts = text.split(separator: "/", maxSplits: 1).map(String.init)
        try expect(
            parts.count == 2 && !parts[0].contains("."),
            "\"\(text)\" is no test. Write its target and name, such as LedgerTests/total()."
        )
        return TestKey(module: parts[0], suitePath: [], name: parts[1])
    }
}
