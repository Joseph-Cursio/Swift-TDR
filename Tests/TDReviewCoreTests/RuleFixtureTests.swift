@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let pass = Outcome.pass
private let failA = Outcome.fail(site: .assertion)
private let failSetup = Outcome.fail(site: .setup)
private let flaky = Outcome.flaky(failures: 2, runs: 3)
private let harness = Outcome.harnessIncompatible(reason: "overlay")

private func row(
    _ changeClass: ChangeClass,
    _ cells: [Arm: Outcome],
    name: String = "t()",
    framework: String = "swift-testing",
    facts: RowFacts = RowFacts()
) -> MatrixRow {
    Fixture.row(changeClass, cells, name: name, framework: framework, facts: facts)
}

private func modified(
    _ cells: [Outcome], _ changeClass: ChangeClass = .modifiedAssertive, direction: AssertionDirection? = .looser
) -> MatrixRow {
    row(
        changeClass, [.r00: cells[0], .r10: cells[1], .r01: cells[2], .r11: cells[3]],
        facts: RowFacts(direction: direction)
    )
}

/// FI-1 acceptance: every rule has positive and negative fixtures; FI-2, FI-3, NO-4, EX-1, EX-13.
@Suite("Rules: per-rule fixtures")
struct RuleFixtureTests {
    static let unchanged: [RuleCase] = [
        RuleCase("U1 P→P", row(.unchanged, [.r00: pass, .r11: pass]), primary: .u01, absent: [.u02, .z01]),
        RuleCase("U2 P→R", row(.unchanged, [.r00: pass, .r11: failA]), primary: .u02, absent: [.u01]),
        RuleCase("U3 R→P", row(.unchanged, [.r00: failA, .r11: pass]), primary: .u03, absent: [.u02]),
        RuleCase(
            "U4 FAIL@A→FAIL(setup) is one red kind", row(.unchanged, [.r00: failA, .r11: failSetup]),
            primary: .u04, absent: [.u05]
        ),
        RuleCase("U5 FAIL→ERROR", row(.unchanged, [.r00: failA, .r11: .error]), primary: .u05, absent: [.u04]),
        RuleCase("U6 P→SKIPPED", row(.unchanged, [.r00: pass, .r11: .skipped]), primary: .u06, absent: [.gate]),
        RuleCase(
            "U6 disabled on XCTest: SKIPPED gates",
            row(.unchanged, [.r00: pass, .r11: .skipped], framework: "xctest"),
            primary: .gate, absent: [.u06]
        ).reading("R11 SKIPPED"),
        RuleCase(
            "U7 XPASS→XPASS beside U1", row(.unchanged, [.r00: .xpass, .r11: .xpass]), primary: .u07, present: [.u01]
        ),
        RuleCase("U8 P→D", row(.unchanged, [.r00: pass, .r11: .dncUnit]), primary: .u08, absent: [.gate]),
        RuleCase(
            "U9 SKIPPED→SKIPPED", row(.unchanged, [.r00: .skipped, .r11: .skipped]), primary: .u09, absent: [.u01]
        ),
        RuleCase(
            "P→XFAIL: no rule names it", row(.unchanged, [.r00: pass, .r11: .xfail]),
            primary: .gate, absent: [.u01, .u06]
        ).reading("R11 XFAIL"),
        RuleCase("FI-2: R11 FLAKY", row(.unchanged, [.r00: pass, .r11: flaky]), primary: .gate, absent: [.u01, .u02])
            .reading("R11 FLAKY(2/3)"),
        RuleCase(
            "H1 on a harness-incompatible cell", row(.unchanged, [.r00: pass, .r11: harness]),
            primary: .h01, absent: [.gate]
        ),
        RuleCase(
            "B1 suppresses transitions", row(.unchanged, [.r00: pass, .r11: failA]), primary: .b01, absent: [.u02]
        ).baseBroken(),
        RuleCase(
            "Unchanged rows are judged at tier 0", row(.unchanged, [.r00: pass, .r11: pass]), primary: .u01
        ).tier(.zero),
        RuleCase(
            "DNC(collateral) gates, never D", row(.unchanged, [.r00: pass, .r11: .dncCollateral]),
            primary: .gate, absent: [.u08]
        ),
    ]

    static let support: [RuleCase] = [
        RuleCase(
            "S1", row(.supportAffected, [.r00: failA, .r10: failA, .r01: pass, .r11: pass]),
            primary: .s01, present: [.u04], absent: [.s02]
        ),
        RuleCase(
            "S2 (a): R10 P, R11 R", row(.supportAffected, [.r00: pass, .r10: pass, .r01: pass, .r11: failA]),
            primary: .s02, present: [.u01]
        ),
        RuleCase(
            "S2 (b): R R R P", row(.supportAffected, [.r00: failA, .r10: failA, .r01: failA, .r11: pass]),
            primary: .s02, absent: [.s01]
        ),
        RuleCase(
            "S3", row(.supportAffected, [.r00: pass, .r10: failA, .r01: pass, .r11: pass]),
            primary: .s03, present: [.u02]
        ),
        RuleCase(
            "S4", row(.supportAffected, [.r00: pass, .r10: pass, .r01: failA, .r11: pass]),
            primary: .s04, present: [.u01]
        ),
        RuleCase(
            "S4 excluded on a randomised row",
            row(
                .supportAffected, [.r00: pass, .r10: pass, .r01: failA, .r11: pass],
                facts: RowFacts(flags: [.randomisedInputs])
            ),
            primary: .u01, absent: [.s04, .gate]
        ),
        RuleCase(
            "A gated R01 keeps U1 from reading held",
            row(.supportAffected, [.r00: pass, .r10: pass, .r01: flaky, .r11: pass]),
            primary: .gate, present: [.u01]
        ).reading("R01 FLAKY(2/3)"),
        RuleCase(
            "S2 (a) needs no R01", row(.supportAffected, [.r00: pass, .r10: pass, .r01: flaky, .r11: failA]),
            primary: .s02, present: [.u01]
        ),
        RuleCase(
            "Support-affected rows at tier 1", row(.supportAffected, [.r00: pass, .r01: pass, .r11: pass]),
            primary: .gate, absent: [.u01]
        ).tier(.one).reading("R10 not run (tier 1)"),
    ]

    static let new: [RuleCase] = [
        RuleCase("N1", row(.new, [.r01: failA, .r11: pass]), primary: .n01, absent: [.n1i]),
        RuleCase("N1i: red in setup", row(.new, [.r01: failSetup, .r11: pass]), primary: .n1i, absent: [.n01]),
        RuleCase(
            "N1i when the channel reports no failure site", row(.new, [.r01: failA, .r11: pass]),
            primary: .n1i, absent: [.n01]
        ).noAssertionSite(),
        RuleCase("N2", row(.new, [.r01: .dncUnit, .r11: pass]), primary: .n02, absent: [.gate, .n03]),
        RuleCase("N3", row(.new, [.r01: pass, .r11: pass]), primary: .n03, absent: [.n01]).at(.note),
        RuleCase("N4", row(.new, [.r01: pass, .r11: failA]), primary: .n04, absent: [.n03]),
        RuleCase("N4 beside H1", row(.new, [.r01: harness, .r11: failA]), primary: .n04, present: [.h01]),
        RuleCase("H1 alone", row(.new, [.r01: harness, .r11: pass]), primary: .h01, absent: [.n03, .gate]),
        RuleCase("FI-2: R01 FLAKY", row(.new, [.r01: flaky, .r11: pass]), primary: .gate, absent: [.n01, .n03])
            .reading("R01 FLAKY(2/3)"),
        RuleCase(
            "N4 with R01 FLAKY: a readable R11 rules the rest out", row(.new, [.r01: flaky, .r11: failA]),
            primary: .n04, absent: [.gate]
        ),
        RuleCase("N5 SKIPPED", row(.new, [.r01: pass, .r11: .skipped]), primary: .n05),
        RuleCase("N4 at tier 0", row(.new, [.r11: failA]), primary: .n04).tier(.zero),
        RuleCase("Tier 0 new row", row(.new, [.r11: pass]), primary: .gate, absent: [.n03]).tier(.zero)
            .reading("R01 not run (tier 0)"),
        RuleCase("N1 with an XPASS head", row(.new, [.r01: failA, .r11: .xpass]), primary: .u07, present: [.n01]),
        RuleCase("N4 under B1", row(.new, [.r01: pass, .r11: failA]), primary: .n04, present: [.b01]).baseBroken(),
    ]

    static let modifiedCases: [RuleCase] = [
        RuleCase(
            "M1", modified([pass, pass, pass, pass], .modifiedStructural, direction: nil),
            primary: .m01, absent: [.m02]
        ),
        RuleCase("M2 (looser)", modified([pass, pass, pass, pass]), primary: .m02, absent: [.m01, .m2s]),
        RuleCase("M2 (input)", modified([pass, pass, pass, pass], .modifiedInput, direction: nil), primary: .m02),
        RuleCase("M2s", modified([pass, pass, pass, pass], direction: .stricter), primary: .m2s, absent: [.m02]),
        RuleCase("M3", modified([pass, failA, failA, pass]), primary: .m03),
        RuleCase("M4", modified([pass, failA, pass, pass]), primary: .m04),
        RuleCase("M5", modified([pass, pass, failA, pass]), primary: .m05),
        RuleCase("M6", modified([failA, failA, .dncUnit, pass]), primary: .m06, absent: [.gate]),
        RuleCase("M7", modified([failA, pass, pass, pass]), primary: .m07),
        RuleCase(
            "M8 clears the D it names", modified([pass, .dncUnit, pass, pass], .modifiedStructural, direction: nil),
            primary: .m08, absent: [.gate, .m01]
        ),
        RuleCase("M9", modified([pass, pass, pass, failA]), primary: .m09),
        RuleCase("M10", modified([pass, failA, .dncUnit, pass]), primary: .m10),
        RuleCase("M11", modified([pass, pass, .dncUnit, pass]), primary: .m11),
        RuleCase(
            "FI-3: DNC(collateral) never matches {any, D}", modified([failA, failA, .dncCollateral, pass]),
            primary: .gate, absent: [.m06]
        ),
    ]

    static let removed: [RuleCase] = [
        RuleCase(
            "X1 without linkage", row(.dropped, [.r00: pass, .r10: failA]), primary: .x01, absent: [.x1r]
        ).at(.mostSuspicious),
        RuleCase(
            "X1 with linkage but no replacement", row(.dropped, [.r00: pass, .r10: failA], name: "old()"),
            primary: .x01, absent: [.x1r]
        ).linkage(Fixture.linkage(["old()": [Fixture.hunk("Sources/Lib/A.swift", 1, 5)]])),
        RuleCase(
            "X1r through an N1 row on the same hunk", row(.dropped, [.r00: pass, .r10: failA], name: "old()"),
            primary: .x1r, absent: [.x01]
        )
            .also(row(.new, [.r01: failA, .r11: pass], name: "new()"))
            .linkage(Fixture.linkage([
                "old()": [Fixture.hunk("Sources/Lib/A.swift", 1, 5)],
                "new()": [Fixture.hunk("Sources/Lib/A.swift", 1, 5)],
            ])),
        RuleCase("X2", row(.dropped, [.r00: pass, .r10: pass]), primary: .x02).at(.note),
        RuleCase("X2 in a test-only PR", row(.dropped, [.r00: pass, .r10: pass]), primary: .x02)
            .at(.suspicious)
            .testOnly(),
        RuleCase("X4", row(.dropped, [.r00: failA, .r10: pass]), primary: .x04),
        RuleCase(
            "X5 clears the declared cells it names", row(.silenced, [.r00: .skipped, .r10: .xfail]),
            primary: .x05, absent: [.gate]
        ),
        RuleCase(
            "X5 disabled on XCTest", row(.silenced, [.r00: pass, .r10: .skipped], framework: "xctest"),
            primary: .gate, absent: [.x05]
        ).reading("R10 SKIPPED"),
        RuleCase(
            "U7 on a dropped row beside X2", row(.dropped, [.r00: pass, .r10: .xpass]), primary: .u07, present: [.x02]
        ),
    ]

    static let all = unchanged + support + new + modifiedCases + removed + X3RuleCases.all + KnownIssueRuleCases.all
        + ExpectedValueRuleCases.all + OldSupportRuleCases.all + RemovedTargetTests.cases

    @Test("Each fixture's primary, recorded and absent rules", arguments: all)
    func fixture(_ testCase: RuleCase) throws {
        let outcome = try Fixture.evaluate(testCase.rows, context: testCase.context)
        let verdict = try #require(outcome.rows.first?.verdict)
        let recorded = verdict.findings.map(\.rule)
        #expect(verdict.primary == testCase.primary, "recorded \(recorded.map(\.rawValue))")
        for rule in testCase.present {
            #expect(recorded.contains(rule), "\(rule.rawValue) missing from \(recorded.map(\.rawValue))")
        }
        for rule in testCase.absent {
            #expect(!recorded.contains(rule), "\(rule.rawValue) recorded")
        }
        if let reason = testCase.reason {
            #expect(verdict.primaryFinding.reason == reason)
        }
        if let level = testCase.level {
            #expect(verdict.level == level)
        }
        if let whereText = testCase.whereText {
            #expect(FindingTableRenderer.whereText(.row(try #require(outcome.rows.first))) { $0 } == whereText)
        }
    }

    @Test("Every row rule has a positive and a negative fixture (FI-1)")
    func coverage() throws {
        let decidedElsewhere: Set<RuleID> = [.c1a, .c1b, .c02, .c03, .c04, .c05, .cr1, .z01, .gate, .knownFlaky]
        let table = try RuleTable.standard()
        var positive: Set<RuleID> = []
        var negative: Set<RuleID> = []
        for testCase in Self.all {
            let outcome = try Fixture.evaluate(testCase.rows, context: testCase.context)
            let judged = try #require(outcome.rows.first)
            let recorded = Set(judged.verdict?.findings.map(\.rule) ?? [])
            positive.formUnion(recorded)
            let applicable = table.specs.filter { $0.scope.classes.contains(judged.changeClass) }.map(\.id)
            negative.formUnion(Set(applicable).subtracting(recorded))
            if testCase.context.baseBroken == nil { negative.insert(.b01) }
        }
        for rule in RuleID.allCases where !decidedElsewhere.contains(rule) {
            #expect(positive.contains(rule), "no positive fixture for \(rule.rawValue)")
            #expect(negative.contains(rule), "no negative fixture for \(rule.rawValue)")
        }
    }

    @Test("Z1 is reached when a reduced table has no rule for the tuple")
    func catchAll() {
        let table = RuleTable(unchecked: RuleTable.standardSpecs.filter { $0.id != .u05 })
        let engine = FindingsEngine(table: table, context: Fixture.context())
        let outcome = engine.evaluate([row(.unchanged, [.r00: failA, .r11: .error])])
        #expect(outcome.rows.first?.verdict?.primary == .z01)
    }

    @Test("M2's title carries the edit's detail")
    func titleDetail() throws {
        let verdict = try Fixture.verdict(modified([pass, pass, pass, pass]))
        #expect(verdict.primaryFinding.label == "M2 Possibly weakened (looser)")
        let input = try Fixture.verdict(modified([pass, pass, pass, pass], .modifiedInput, direction: nil))
        #expect(input.primaryFinding.label == "M2 Possibly weakened (input)")
    }

    @Test("FI-2's text form: Indeterminate: R01 FLAKY(2/3)")
    func indeterminateText() throws {
        let verdict = try Fixture.verdict(row(.new, [.r01: flaky, .r11: pass]))
        #expect(verdict.primaryFinding.longLabel == "Indeterminate: R01 FLAKY(2/3)")
        #expect(verdict.primaryFinding.label == "R01 FLAKY(2/3)")
    }
}
