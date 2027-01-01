@testable import TDReviewCore

/// S5 and the rules that yield to it (E133): a support change that fails on the old code expects something new.
/// Where that isn't plain, S3 stands and no gate finding names R01.
enum ExpectedValueRuleCases {
    private static let failA = Outcome.fail(site: .assertion)

    private static func row(
        r01: Outcome, r10: Outcome = failA, r11: Outcome = .pass, random: Bool = false
    ) -> MatrixRow {
        FindingsFixture.row(
            .supportAffected, [.r00: .pass, .r10: r10, .r01: r01, .r11: r11],
            facts: RowFacts(flags: random ? [.randomisedInputs] : [])
        )
    }

    private static func stands(_ name: String, _ row: MatrixRow) -> RuleCase {
        RuleCase(name, row, primary: .s03, present: [.u02], absent: [.s05, .gate])
    }

    static let all: [RuleCase] = [
        RuleCase("S5", row(r01: failA), primary: .s05, absent: [.s03, .u02, .gate]).at(.verify),
        RuleCase("S5 on any red", row(r01: .error, r10: .crash), primary: .s05, absent: [.s03, .u02, .gate]),
        stands("S3 where the new support passes on the old code", row(r01: .pass)),
        stands("S3 on a randomised row", row(r01: failA, random: true)),
        stands("S3 where the new support doesn't compile on the old code", row(r01: .dncUnit)),
        stands("S3 where R01 is flaky", row(r01: .flaky(failures: 2, runs: 3))),
        stands("S3 where R01 is skipped", row(r01: .skipped)),
        RuleCase("U2 where the test still fails", row(r01: failA, r11: failA), primary: .u02, absent: [.s05]),
        RuleCase(
            "A stopped S5 adds nothing to what stopped S3", row(r01: .skipped, r11: .skipped),
            primary: .gate, absent: [.s05]
        ).reading("R11 SKIPPED"),
    ]
}
