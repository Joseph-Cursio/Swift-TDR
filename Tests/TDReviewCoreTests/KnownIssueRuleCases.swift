@testable import TDReviewCore

private let failA = Outcome.fail(site: .assertion)

private func row(
    _ changeClass: ChangeClass,
    _ cells: [Arm: Outcome],
    framework: String = "swift-testing",
    direction: AssertionDirection? = nil
) -> MatrixRow {
    FindingsFixture.row(changeClass, cells, framework: framework, facts: RowFacts(direction: direction))
}

/// The old version on old and new code, then the new version on old and new code, as §7.7 writes them.
private func edited(_ cells: [Outcome], direction: AssertionDirection = .looser) -> MatrixRow {
    row(
        .modifiedAssertive, [.r00: cells[0], .r10: cells[1], .r01: cells[2], .r11: cells[3]], direction: direction
    )
}

/// E127: XFAIL reads as a pass where no cell the row reads is PASS or XPASS.
enum KnownIssueRuleCases {
    static let all = unedited + support + new + modified + removed

    static let unedited: [RuleCase] = [
        RuleCase(
            "U2 XFAIL→R", row(.unchanged, [.r00: .xfail, .r11: failA]), primary: .u02, absent: [.gate, .u10]
        ).at(.suspicious),
        RuleCase("U3 R→XFAIL", row(.unchanged, [.r00: failA, .r11: .xfail]), primary: .u03, absent: [.gate]),
        RuleCase("U6 XFAIL→SKIPPED", row(.unchanged, [.r00: .xfail, .r11: .skipped]), primary: .u06, absent: [.gate]),
        RuleCase("U8 XFAIL→D", row(.unchanged, [.r00: .xfail, .r11: .dncUnit]), primary: .u08, absent: [.gate]),
        RuleCase(
            "U10 is not held", row(.unchanged, [.r00: .xfail, .r11: .xfail]), primary: .u10, absent: [.u01, .gate]
        ).at(.neutral),
        RuleCase("XFAIL→PASS says two things", row(.unchanged, [.r00: .xfail, .r11: .pass]), primary: .gate)
            .reading("R00 XFAIL"),
        RuleCase("XPASS→XFAIL says two things", row(.unchanged, [.r00: .xpass, .r11: .xfail]), primary: .gate)
            .reading("R11 XFAIL"),
        RuleCase("U7 on XFAIL→XPASS", row(.unchanged, [.r00: .xfail, .r11: .xpass]), primary: .u07, absent: [.u10]),
        RuleCase(
            "SKIPPED→XFAIL names the skip alone", row(.unchanged, [.r00: .skipped, .r11: .xfail]), primary: .gate
        ).reading("R00 SKIPPED"),
        RuleCase(
            "XFAIL→FLAKY names the flaky cell alone",
            row(.unchanged, [.r00: .xfail, .r11: .flaky(failures: 1, runs: 3)]), primary: .gate
        ).reading("R11 FLAKY(1/3)"),
        RuleCase(
            "A channel that can't report known issues gates", row(
                .unchanged, [.r00: .xfail, .r11: .xfail], framework: "xctest"
            ), primary: .gate, absent: [.u10]
        ),
        RuleCase("B1 judges no known issue", row(.unchanged, [.r00: .xfail, .r11: failA]), primary: .b01).baseBroken(),
    ]

    static let support: [RuleCase] = [
        RuleCase(
            "S3 XFAIL, R, XFAIL", row(.supportAffected, [.r00: .xfail, .r10: failA, .r01: .xfail, .r11: .xfail]),
            primary: .s03, present: [.u02]
        ),
        RuleCase(
            "U10 on all four cells", row(.supportAffected, [.r00: .xfail, .r10: .xfail, .r01: .xfail, .r11: .xfail]),
            primary: .u10, absent: [.gate]
        ),
        RuleCase(
            "New support that makes the known issue go away isn't neutral",
            row(.supportAffected, [.r00: .xfail, .r10: .xfail, .r01: .pass, .r11: .pass]),
            primary: .gate, absent: [.u10]
        ),
        RuleCase(
            "New support that turns a pass into a known issue isn't held",
            row(.supportAffected, [.r00: .pass, .r10: failA, .r01: .xfail, .r11: .xfail]),
            primary: .gate, present: [.u02]
        ),
    ]

    static let new: [RuleCase] = [
        RuleCase("N6", row(.new, [.r01: failA, .r11: .xfail]), primary: .n06, absent: [.n01, .n05, .n07]).at(.verify),
        RuleCase(
            "N7 where the channel reports no failure site", row(.new, [.r01: failA, .r11: .xfail]),
            primary: .n07, absent: [.n06]
        ).noAssertionSite(),
        RuleCase("N7 PASS→XFAIL", row(.new, [.r01: .pass, .r11: .xfail]), primary: .n07, absent: [.n03, .n05, .gate]),
        RuleCase("N7 XPASS→XFAIL", row(.new, [.r01: .xpass, .r11: .xfail]), primary: .n07, absent: [.n06, .gate]),
        RuleCase("N7 ERROR→XFAIL", row(.new, [.r01: .error, .r11: .xfail]), primary: .n07, absent: [.n1i, .gate]),
        RuleCase("N7 D→XFAIL", row(.new, [.r01: .dncUnit, .r11: .xfail]), primary: .n07, absent: [.n02, .gate]),
        RuleCase("N3 XFAIL→XFAIL", row(.new, [.r01: .xfail, .r11: .xfail]), primary: .n03, absent: [.n07, .gate])
            .at(.note),
        RuleCase("A known issue at tier 0", row(.new, [.r11: .xfail]), primary: .gate).tier(.zero)
            .reading("R01 not run (tier 0)"),
        RuleCase("N4 XFAIL→R", row(.new, [.r01: .xfail, .r11: failA]), primary: .n04, absent: [.gate]),
    ]

    static let modified: [RuleCase] = [
        RuleCase("M2 with a known issue", edited([.xfail, .xfail, .xfail, .xfail]), primary: .m02, absent: [.gate]),
        RuleCase("M3 with a known issue", edited([.xfail, failA, failA, .xfail]), primary: .m03, absent: [.gate]),
        RuleCase("M4 with a known issue", edited([.xfail, failA, .xfail, .xfail]), primary: .m04),
        RuleCase("M5 with a known issue", edited([.xfail, .xfail, failA, .xfail]), primary: .m05),
        RuleCase("M6 with a known issue", edited([failA, failA, .xfail, .xfail]), primary: .m06),
        RuleCase("M8 from a known issue", edited([.xfail, .dncUnit, .dncUnit, .xfail]), primary: .m08),
        RuleCase(
            "An edit that takes the known issue out says two things", edited([.xfail, .xfail, .pass, .pass]),
            primary: .gate
        ).reading("R00 XFAIL · R10 XFAIL"),
        RuleCase(
            "A known issue that ends in a test edited around it", edited([.xfail, .xpass, .xfail, .xpass]),
            primary: .gate, present: [.u07]
        ),
    ]

    static let removed: [RuleCase] = [
        RuleCase("X1 XFAIL→R", row(.dropped, [.r00: .xfail, .r10: failA]), primary: .x01).at(.mostSuspicious),
        RuleCase("X2 XFAIL→XFAIL", row(.dropped, [.r00: .xfail, .r10: .xfail]), primary: .x02, absent: [.gate]),
        RuleCase("X3 XFAIL→D", row(.dropped, [.r00: .xfail, .r10: .dncUnit]), primary: .x03, absent: [.gate]),
        RuleCase("X4 R→XFAIL", row(.dropped, [.r00: failA, .r10: .xfail]), primary: .x04, absent: [.gate]),
    ]
}
