/// §7.7 "New": R01 → R11 (E35). N4 and N5 read R11 only. N6 and N7 judge a known issue at head, and N3 one
/// that the old code has too (E127).
public enum NewRules {
    static let scope: RuleScope = .rows([.new])

    /// E35, E127: N1, N1i and N2–N7.
    public static let specs: [RuleSpec] = [
        RuleSpec(
            .n01, .expected, RuleText("Demonstrates change", flagged: "—", benign: "—"),
            scope: scope, pattern: .cells(CellConstraint(.old, .rAtAssertion), CellConstraint(.new, .pass))
        ).requiring(.assertionSite)
            .bucket(.discriminate)
            .grouped(by: .old)
            .withoutKnownIssues()
            .prd("R@A→P"),
        RuleSpec(
            .n1i, .note,
            RuleText(
                "Fails on old code for an incidental reason",
                flagged: "It fails on the old code, but not at a check in the test itself: in its setup, in a helper, "
                    + "or by an error",
                benign: "The setup or the helper really depends on the new behaviour"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .rNotAtAssertion), CellConstraint(.new, .pass))
        ).bucket(.noBeforeEvidence).grouped(by: .old).withoutKnownIssues().prd("R (not @A)→P"),
        RuleSpec(
            .n02, .uninformative,
            RuleText(
                "New API covered", flagged: "No evidence it tells old from new",
                benign: "A new API cannot be called on old code. Ablation (M6) can supply evidence"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .dnc), CellConstraint(.new, .pass))
        ).bucket(.noBeforeEvidence).grouped(by: .old).withoutKnownIssues().prd("D→P"),
        RuleSpec(
            .n03, .note,
            RuleText(
                "Does not discriminate", flagged: "It passes without the change",
                benign: "A characterisation or edge-case test, or a property whose generator did not reach the failing "
                    + "region in n trials (n shown)"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .pass), CellConstraint(.new, .pass))
        ).escalating(.linksUnclaimedHunk, to: .suspicious).bucket(.passOnBoth).prd("P→P"),
        RuleSpec(
            .n04, .suspicious, RuleText("Red new test", flagged: "It ships failing", benign: "A TDD red step"),
            scope: scope, pattern: .cells(CellConstraint(.new, .red))
        ).pendingInCommitReview(true)
            .bucket(.redOrSilencedAtHead)
            .grouped(by: .new)
            .prd("R11 R (reads R11 only; any R01 cell, including D or HARNESS-INCOMPATIBLE)"),
        RuleSpec(
            .n05, .suspicious,
            RuleText("Born silenced", flagged: "It asserts nothing at head", benign: "An environment-gated test"),
            scope: scope, pattern: .cells(CellConstraint(.new, .skipped))
        ).requiring(.reportsSkipped).bucket(.redOrSilencedAtHead).grouped(by: .new).prd("R11 SKIPPED"),
        RuleSpec(
            .n06, .verify,
            RuleText(
                "Demonstrates change, with a known issue",
                flagged: "A check fails on the old code and holds on the new, where a known issue happens too. "
                    + "Confirm that issue",
                benign: "A test that a helper reports a failure"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .rAtAssertion), CellConstraint(.new, .xfail))
        ).requiring(.assertionSite, .reportsExpectedFailure)
            .bucket(.discriminate)
            .grouped(by: .old)
            .prd("R@A→XFAIL"),
        RuleSpec(
            .n07, .suspicious,
            RuleText(
                "Known issue on the new code only",
                flagged: "Its known issue happens on the new code, and the old code doesn't show it",
                benign: "A test that a new or repaired helper reports a failure"
            ),
            scope: scope,
            pattern: RowPattern(
                PatternAlternative(CellConstraint(.old, .pass), CellConstraint(.new, .xfail)),
                PatternAlternative(CellConstraint(.old, .rNotAtAssertion), CellConstraint(.new, .xfail)),
                PatternAlternative(CellConstraint(.old, .dnc), CellConstraint(.new, .xfail)),
                PatternAlternative(CellConstraint(.old, .xfail), CellConstraint(.new, .newKnownIssue))
            )
        ).requiring(.reportsExpectedFailure)
            .bucket(.redOrSilencedAtHead)
            .grouped(by: .new)
            .withoutKnownIssues()
            .prd("{P, R (not @A), D}→XFAIL; XFAIL→XFAIL with an issue on the new code only"),
    ]
}
