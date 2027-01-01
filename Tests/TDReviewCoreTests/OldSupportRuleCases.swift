@testable import TDReviewCore

/// U8 and S6 on Support-affected rows whose old support doesn't compile with the new code (E144).
enum OldSupportRuleCases {
    private static let failA = Outcome.fail(site: .assertion)

    private static func row(r11: Outcome, r01: Outcome = .dncUnit, r00: Outcome = .pass) -> MatrixRow {
        FindingsFixture.row(.supportAffected, [.r00: r00, .r10: .dncUnit, .r01: r01, .r11: r11])
    }

    private static func indeterminate(_ name: String, _ row: MatrixRow, _ reason: String) -> RuleCase {
        RuleCase(name, row, primary: .gate, absent: [.u08, .s06]).reading(reason)
    }

    static let all: [RuleCase] = [
        RuleCase("U8 where the test doesn't compile at head either", row(r11: .dncUnit), primary: .u08, absent: [
            .s06, .gate,
        ]).at(.suspicious),
        indeterminate(
            "A test that passes at head isn't said not to compile there", row(r11: .pass),
            "R01 DNC(unit) · R10 DNC(unit)"
        ),
        indeterminate(
            "So is one whose new support passes on the old code", row(r11: .pass, r01: .pass), "R10 DNC(unit)"
        ),
        RuleCase("S6", row(r11: failA), primary: .s06, absent: [.u08, .u02, .gate]).at(.suspicious),
        RuleCase("S6 on any red", row(r11: .crash), primary: .s06, absent: [.u08, .gate]),
        RuleCase("S6 whatever R01 is", row(r11: failA, r01: .skipped), primary: .s06, absent: [.gate]),
        indeterminate("A test that failed before, too, is no S6", row(r11: failA, r00: failA), "R10 DNC(unit)"),
        indeterminate("A skip at head is no S6", row(r11: .skipped), "R01 DNC(unit) · R10 DNC(unit) · R11 SKIPPED"),
    ]
}
