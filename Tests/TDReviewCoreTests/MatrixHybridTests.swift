@testable import TDReviewCore
import Testing

/// §6.6, FI-10, EX-3, EX-5, EX-6: the matrix with the hybrid arms.
@Suite("Matrix with hybrid arms: pairs per class, cell precedence, selection cells, repeat requests")
struct MatrixHybridTests {
    private static func key(_ name: String) -> TestKey {
        TestKey(module: "M", suitePath: ["S"], name: name)
    }

    private static func classified(_ name: String, _ changeClass: ChangeClass) -> ClassifiedRow {
        let key = key(name)
        return ClassifiedRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: [.dropped].contains(changeClass) ? nil : key,
            changeClass: changeClass,
            framework: "swift-testing",
            file: "Tests/M/S.swift"
        )
    }

    private static func result(_ name: String, _ outcome: Outcome) -> TestRunResult {
        TestRunResult(
            key: key(name), runnerID: "M.S/\(name)", file: "Tests/M/S.swift", cell: CellResult(outcome: outcome)
        )
    }

    private static func arm(
        _ arm: Arm,
        _ cells: [String: Outcome],
        selection: SelectionSummary? = nil,
        selected: [String: Outcome] = [:]
    ) -> ArmResult {
        ArmResult(
            arm: arm, status: .ran, tests: cells.map { result($0.key, $0.value) }, selection: selection,
            selectionTests: selected.map { result($0.key, $0.value) }
        )
    }

    private static func rows(_ classified: [ClassifiedRow], tier: Tier, arms: [ArmResult]) -> [MatrixRow] {
        MatrixBuilder(tier: tier, arms: arms).rows(
            for: ClassificationResult(rows: classified, changedPaths: [], disclosures: [], warnings: [])
        )
    }

    @Test("FI-10 pairs: New R01/R11, Dropped R00/R10, Modified either pair, only arms in the tier")
    func pairs() {
        #expect(ComparisonPairs.pairs(for: .new, tier: .one) == [ArmPair(old: .r01, new: .r11)])
        #expect(ComparisonPairs.pairs(for: .new, tier: .zero).isEmpty)
        #expect(ComparisonPairs.pairs(for: .dropped, tier: .one).isEmpty)
        #expect(ComparisonPairs.pairs(for: .silenced, tier: .two) == [ArmPair(old: .r00, new: .r10)])
        #expect(ComparisonPairs.pairs(for: .modifiedInput, tier: .two)
            == [ArmPair(old: .r00, new: .r10), ArmPair(old: .r01, new: .r11)])
        #expect(ComparisonPairs.partner(of: .r01) == .r11)
        #expect(ComparisonPairs.partner(of: .r10) == .r00)
        #expect(MatrixBuilder.meaningful(.expectationRerecorded, in: .r01))
    }

    @Test("FI-10 at Tier 2: an N row R01 P / R11 R counts; M4 counts once; a dropped row with R10 FLAKY does not")
    func membership() {
        let rows = Self.rows([
            Self.classified("n()", .new), Self.classified("m()", .modifiedAssertive),
            Self.classified("d()", .dropped), Self.classified("u()", .unchanged),
        ], tier: .two, arms: [
            Self.arm(.r00, ["m()": .pass, "d()": .pass, "u()": .pass]),
            Self.arm(.r01, ["n()": .pass, "m()": .pass]),
            Self.arm(.r10, ["m()": .fail(site: .assertion), "d()": .flaky(failures: 1, runs: 3)]),
            Self.arm(.r11, ["n()": .fail(site: .assertion), "m()": .fail(site: .assertion), "u()": .pass]),
        ])
        #expect(rows.filter(\.changesOutcome).map(\.key.name).sorted() == ["m()", "n()"])
    }

    @Test("Cell precedence: HARNESS-INCOMPATIBLE arm, not-run arm, a build-failed arm's own cell before DNC(target)")
    func precedence() {
        let classified = [Self.classified("n()", .new)]
        let incompatible = ArmResult(arm: .r01, status: .harnessIncompatible, statusDetail: "package-level")
        #expect(Self.rows(classified, tier: .one, arms: [incompatible])[0].outcome(.r01)
            == .harnessIncompatible(reason: "package-level"))
        let skipped = ArmResult(arm: .r01, status: .notRun, statusDetail: "base broken")
        #expect(Self.rows(classified, tier: .one, arms: [skipped])[0].outcome(.r01) == .notMeaningful)
        let failed = ArmResult(arm: .r11, status: .buildFailed, tests: [Self.result("n()", .dncUnit)])
        #expect(Self.rows(classified, tier: .one, arms: [failed])[0].outcome(.r11) == .dncUnit)
        let bare = ArmResult(arm: .r11, status: .buildFailed)
        #expect(Self.rows(classified, tier: .one, arms: [bare])[0].outcome(.r11) == .dncTarget)
    }

    @Test("EX-6: a pure cell of a selected row comes from the selection run, the differing full run kept beside it")
    func selectionCells() {
        let selection = SelectionSummary(hybrid: .r01, keys: [Self.key("n()")], isFull: false)
        let rows = Self.rows([Self.classified("n()", .new), Self.classified("u()", .unchanged)], tier: .one, arms: [
            Self.arm(.r00, ["u()": .pass]),
            Self.arm(.r01, ["n()": .pass]),
            Self.arm(
                .r11, ["n()": .fail(site: .assertion), "u()": .pass], selection: selection, selected: ["n()": .pass]
            ),
        ])
        let new = rows[0]
        let r11 = new.cells.first { $0.arm == .r11 }
        #expect(r11?.run == .selection)
        #expect(r11?.cell.outcome == .pass)
        #expect(r11?.fullRunCell?.outcome == .fail(site: .assertion))
        #expect(new.selectionDependent)
        #expect(!new.changesOutcome)
        #expect(rows[1].cells.first { $0.arm == .r11 }?.run == .full)
    }

    @Test("EX-6: a known issue in the selection run and a skip in the full run are two readings")
    func knownIssueAgainstSkip() {
        let selection = SelectionSummary(hybrid: .r01, keys: [Self.key("n()")], isFull: false)
        for (full, dependent) in [(Outcome.skipped, true), (.xfail, false)] {
            let rows = Self.rows([Self.classified("n()", .new)], tier: .one, arms: [
                Self.arm(.r01, ["n()": .xfail]),
                Self.arm(.r11, ["n()": full], selection: selection, selected: ["n()": .xfail]),
            ])
            #expect(rows[0].selectionDependent == dependent)
        }
    }

    @Test("EX-5: a differing pair's cells and a hybrid cell beside a red cell (with its partner) are requested")
    func repeatRequests() {
        let rows = Self.rows([
            Self.classified("n()", .new), Self.classified("s()", .supportAffected), Self.classified("h()", .unchanged),
        ], tier: .two, arms: [
            Self.arm(.r00, ["s()": .pass, "h()": .pass]),
            Self.arm(.r01, ["n()": .pass, "s()": .fail(site: .assertion)]),
            Self.arm(.r10, ["s()": .pass]),
            Self.arm(.r11, ["n()": .fail(site: .assertion), "s()": .pass, "h()": .pass]),
        ])
        let requests = MatrixBuilder(tier: .two, arms: []).repeatRequests(rows)
        #expect(requests == [
            RepeatRequest(row: RowIdentity(key: Self.key("n()")), arms: [.r01, .r11]),
            RepeatRequest(row: RowIdentity(key: Self.key("s()")), arms: [.r00, .r01, .r10, .r11]),
        ])
    }

    @Test("EX-5: R00 and R11 are requested where S6 compares them, and not when the test passes at head (E144)")
    func requestsBesideOldSupport() {
        let row = { (head: Outcome, old: Outcome) in
            FindingsFixture.row(.supportAffected, [.r00: .pass, .r10: old, .r01: .dncUnit, .r11: head])
        }
        let builder = MatrixBuilder(tier: .two, arms: [])
        let red = row(.fail(site: .assertion), .dncUnit)
        #expect(builder.repeatRequests([red]) == [RepeatRequest(row: red.identity, arms: [.r00, .r11])])
        #expect(builder.repeatRequests([row(.pass, .dncUnit)]).isEmpty)
        #expect(builder.repeatRequests([row(.fail(site: .assertion), .dncCollateral)]).isEmpty)
    }

    @Test("B1: a base that needed compile repair is broken")
    func repairedBase() {
        let round = RepairRound(number: 1, target: nil, excluded: ["Tests/M/S.swift"], diagnostics: 1)
        let repair = RepairReport(rounds: [round])
        let builder = MatrixBuilder(tier: .two, arms: [ArmResult(arm: .r00, status: .ran, repair: repair)])
        #expect(builder.baseBroken([])?.hasPrefix("the base tests needed compile repair") == true)
    }

    @Test("B1: a base test left out counts as repair, and a test of a file excluded later counts as the file (E145)")
    func leftOutBase() {
        let test = LeftOutTest(test: "M/a()", file: "Tests/M/S.swift")
        let left = RepairRound(number: 1, target: nil, excluded: [], diagnostics: 1, leftOut: [test])
        var repair = RepairReport(rounds: [left])
        #expect(repair.repaired && repair.leftOut == [test])
        let builder = MatrixBuilder(tier: .two, arms: [ArmResult(arm: .r00, status: .ran, repair: repair)])
        #expect(builder.baseBroken([]) == "the base tests needed compile repair (EX-4): 1 test(s) left out, "
            + "0 file(s) excluded, 0 target(s) not loaded")
        repair.rounds.append(RepairRound(number: 2, target: "M", excluded: ["Tests/M/S.swift"], diagnostics: 1))
        #expect(repair.leftOut.isEmpty && repair.excluded == ["Tests/M/S.swift"])
        let lines = MatrixRenderer.armDetailLines(ArmResult(arm: .r01, status: .ran, repair: repair))
        #expect(lines == [
            "    repair round 1 (whole build) left out M/a() (Tests/M/S.swift) (1 diagnostic(s), EX-4)",
            "    repair round 2 (M alone) excluded Tests/M/S.swift (1 diagnostic(s), EX-4)",
        ])
    }

    @Test("A cell that did not compile shows the compiler's messages, three at most; no other cell does (E145)")
    func compilerLines() {
        let issue = IssueEvidence(location: nil, message: "left out", details: ["f:1: a", "f:2: b", "f:3: c", "f:4: d"])
        let shown = { (outcome: Outcome) in
            MatrixRenderer.compilerLines(issue, of: CellResult(outcome: outcome, issues: [issue]))
        }
        #expect(shown(.dncUnit) == ["f:1: a", "f:2: b", "f:3: c", "and 1 more"])
        #expect(shown(.dncCollateral) == shown(.dncUnit))
        #expect(shown(.fail(site: .assertion)).isEmpty)
    }
}
