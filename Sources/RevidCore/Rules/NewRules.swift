/// §7.7 "New": R01 → R11 (E35). N4 and N5 read R11 only.
public enum NewRules {
    static let scope: RuleScope = .rows([.new])

    /// E35: N1, N1i and N2–N5.
    public static let specs: [RuleSpec] = [
        RuleSpec(
            .n01, .expected, RuleText("Demonstrates change", flagged: "—", benign: "—"),
            scope: scope, pattern: .cells(CellConstraint(.old, .rAtAssertion), CellConstraint(.new, .pass))
        ).requiring(.assertionSite).bucket(.discriminate).grouped(by: .old).prd("R@A→P"),
        RuleSpec(
            .n1i, .note,
            RuleText(
                "Fails on old code for an incidental reason", flagged: "Red in setup, not at the claimed assertion",
                benign: "The setup really depends on the new behaviour"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .rNotAtAssertion), CellConstraint(.new, .pass))
        ).bucket(.noBeforeEvidence).grouped(by: .old).prd("R (not @A)→P"),
        RuleSpec(
            .n02, .uninformative,
            RuleText(
                "New API covered", flagged: "No evidence it tells old from new",
                benign: "A new API cannot be called on old code. Ablation (M6) can supply evidence"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .dnc), CellConstraint(.new, .pass))
        ).bucket(.noBeforeEvidence).grouped(by: .old).prd("D→P"),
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
            RuleText("Born silenced", flagged: "It asserts nothing at head", benign: "A documented known issue"),
            scope: scope,
            pattern: RowPattern(
                PatternAlternative(CellConstraint(.new, .skipped), requires: [.reportsSkipped]),
                PatternAlternative(CellConstraint(.new, .xfail), requires: [.reportsExpectedFailure])
            )
        ).bucket(.redOrSilencedAtHead).grouped(by: .new).prd("R11 SKIPPED or XFAIL"),
    ]
}
