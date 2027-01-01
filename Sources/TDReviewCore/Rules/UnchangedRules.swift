/// §7.7 "Unchanged and support-affected": the U-rules (E35). On Support-affected rows they read
/// the code effect, R00 → R10; U7 reads every class's new-code cells.
public enum UnchangedRules {
    static let classes: RuleScope = .rows([.unchanged, .supportAffected])

    /// E35, E127: U1–U10.
    public static let specs: [RuleSpec] = [
        RuleSpec(
            .u01, .neutral,
            RuleText("Held", flagged: "Counted with its denominator (FI-10)", benign: "Weak tests also hold"),
            scope: classes, pattern: .cells(CellConstraint(.old, .pass), CellConstraint(.new, .pass))
        ).withoutKnownIssues().prd("P→P"),
        RuleSpec(
            .u02, .suspicious,
            RuleText(
                "Regression", flagged: "Same spec, different result",
                benign: "An intended change whose test was not updated"
            ),
            scope: classes, pattern: .cells(CellConstraint(.old, .pass), CellConstraint(.new, .red))
        ).grouped(by: .new).yielding(to: .s05).prd("P→R, unless S5"),
        RuleSpec(
            .u03, .note,
            RuleText(
                "Incidental fix", flagged: "Behaviour moved with no test written for it",
                benign: "A real fix the author did not mention"
            ),
            scope: classes, pattern: .cells(CellConstraint(.old, .red), CellConstraint(.new, .pass))
        ).grouped(by: .old).prd("R→P"),
        RuleSpec(
            .u04, .neutral, RuleText("Pre-existing failure", flagged: "—", benign: "Known breakage"),
            scope: classes,
            pattern: .cells(
                CellConstraint(.old, .red), CellConstraint(.new, .red), relations: [CellRelation(.old, .new, .same)]
            )
        ).grouped(by: .new).prd("R→R, same kind"),
        RuleSpec(
            .u05, .note,
            RuleText(
                "Failure changed shape", flagged: "An already-failing path changed behaviour",
                benign: "Only a message or stack change"
            ),
            scope: classes,
            pattern: .cells(
                CellConstraint(.old, .red), CellConstraint(.new, .red),
                relations: [CellRelation(.old, .new, .different)]
            )
        ).grouped(by: .new).prd("R→R, kind changed"),
        RuleSpec(
            .u06, .suspicious,
            RuleText(
                "Newly skipped at runtime", flagged: "A guarantee stopped being checked",
                benign: "An environment-gated test on a different host"
            ),
            scope: classes, pattern: .cells(CellConstraint(.old, .pass), CellConstraint(.new, .skipped))
        ).requiring(.reportsSkipped).grouped(by: .new).prd("P→SKIPPED"),
        RuleSpec(
            .u07, .note,
            RuleText(
                "Known issue no longer reproduces",
                flagged: "The recorded issue stopped happening, so the test fails now if it still has its "
                    + "`withKnownIssue`",
                benign: "Fixed on purpose; the marker is not yet removed"
            ),
            scope: .allRows, pattern: .cells(CellConstraint(.newCode, .xpass))
        ).requiring(.reportsXPass).prd("head-side XPASS (any class)"),
        RuleSpec(
            .u08, .suspicious,
            RuleText(
                "Unchanged test no longer compiles at head", flagged: "The PR breaks its own suite's build",
                benign: "An API change whose test edits are missing"
            ),
            // R11 too: on a Support-affected row `.new` is R10, where the old support may be all that fails (E144).
            scope: classes,
            pattern: .cells(
                CellConstraint(.old, .any), CellConstraint(.new, .dnc), CellConstraint(.arm(.r11), .dnc)
            )
        ).grouped(by: .new).prd("any→D, and R11 D"),
        RuleSpec(
            .u09, .neutral, RuleText("Skipped both sides", flagged: "Not counted as held", benign: "—"),
            // R11 too: on a Support-affected row a test that was switched on again runs there (E147).
            scope: classes,
            pattern: .cells(
                CellConstraint(.old, .skipped), CellConstraint(.new, .skipped), CellConstraint(.arm(.r11), .skipped)
            )
        ).requiring(.reportsSkipped).prd("SKIPPED→SKIPPED, and R11 SKIPPED"),
        RuleSpec(
            .u10, .neutral, RuleText("Known issue on both sides", flagged: "Not counted as held", benign: "—"),
            scope: classes, pattern: .cells(CellConstraint(.old, .xfail), CellConstraint(.new, .xfail))
        ).when(.knownIssuePasses).requiring(.reportsExpectedFailure).prd("XFAIL→XFAIL, and no other cell green"),
    ]
}
