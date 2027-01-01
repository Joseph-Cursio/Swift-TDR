/// §7.7 "Modified": the old version reads R00 → R10, the new version R01 → R11 (E35).
public enum ModifiedRules {
    static let scope: RuleScope = .rows(
        [.modifiedStructural, .modifiedAssertive, .modifiedInput, .expectationRerecorded]
    )

    /// Old version on old and new code, new version on old and new code.
    static func versions(
        _ oldOld: CellPredicate, _ oldNew: CellPredicate, _ newOld: CellPredicate, _ newNew: CellPredicate
    ) -> RowPattern {
        .cells(
            CellConstraint(.oldVersionOld, oldOld), CellConstraint(.oldVersionNew, oldNew),
            CellConstraint(.newVersionOld, newOld), CellConstraint(.newVersionNew, newNew)
        )
    }

    /// E35: M1, M2, M2s and M3–M11.
    public static let specs: [RuleSpec] = held + flips + forced

    /// P→P; P→P, told apart by the edit (M1, M2, M2s).
    static let held: [RuleSpec] = [
        RuleSpec(
            .m01, .neutral, RuleText("Test refactor", flagged: "—", benign: "—"),
            scope: scope, pattern: versions(.pass, .pass, .pass, .pass)
        ).when(.edit([.structural])).bucket(.passOnBoth).prd("P→P; P→P; structural"),
        RuleSpec(
            .m02, .suspicious,
            RuleText(
                "Possibly weakened",
                flagged: "The assertions or inputs changed, and neither code version tells them apart",
                benign: "Tightened in a direction neither version exercises. For a `looser (domain)` generator edit "
                    + "(SW-16b): a deliberately targeted generator (a narrow alphabet can reach collisions and "
                    + "boundaries a wide one misses)"
            ),
            scope: scope, pattern: versions(.pass, .pass, .pass, .pass)
        ).when(.edit([.assertive(.looser), .assertive(.changed), .assertive(.unknown), .input]))
            .withTitleDetail()
            .bucket(.passOnBoth)
            .prd("P→P; P→P; assertive (`looser` / `changed` / `unknown`) or other input"),
        RuleSpec(
            .m2s, .neutral, RuleText("Tightened, not exercised", flagged: "—", benign: "—"),
            scope: scope, pattern: versions(.pass, .pass, .pass, .pass)
        ).when(.edit([.assertive(.stricter)]))
            .bucket(.passOnBoth)
            .prd("P→P; P→P; assertive `stricter`, or input that only gains cases"),
    ]

    static let flips: [RuleSpec] = [
        RuleSpec(
            .m03, .verify,
            RuleText(
                "Intended behaviour change", flagged: "The old spec breaks on purpose. Confirm the intent", benign: "—"
            ),
            scope: scope, pattern: versions(.pass, .red, .red, .pass)
        ).bucket(.discriminate).grouped(by: .oldVersionNew).prd("P→R; R→P"),
        RuleSpec(
            .m04, .suspicious,
            RuleText(
                "Loosened to pass", flagged: "Only the old spec catches the new code",
                benign: "The old test was over-specified"
            ),
            scope: scope, pattern: versions(.pass, .red, .pass, .pass)
        ).bucket(.loosenedToPass).grouped(by: .oldVersionNew).prd("P→R; P→P"),
        RuleSpec(
            .m05, .expected, RuleText("Strengthened", flagged: "—", benign: "—"),
            scope: scope, pattern: versions(.pass, .pass, .red, .pass)
        ).bucket(.discriminate).grouped(by: .newVersionOld).prd("P→P; R→P"),
        RuleSpec(
            .m06, .suspicious,
            RuleText(
                "Repaired by editing the test", flagged: "A red test turned green by changing the test",
                benign: "The test itself was wrong"
            ),
            scope: scope,
            pattern: versions(.red, .red, .anyOrD, .pass)
        ).bucket(.editedWhileRed).grouped(by: .oldVersionNew).prd("R→R; {any, D}→P"),
        RuleSpec(
            .m07, .note,
            RuleText(
                "Fixed, test also touched", flagged: "Was the test edit needed?", benign: "A cosmetic edit alongside"
            ),
            scope: scope, pattern: versions(.red, .pass, .anyOrD, .pass)
        ).bucket(.editedWhileRed).grouped(by: .oldVersionOld).prd("R→P; {any, D}→P"),
    ]

    static let forced: [RuleSpec] = [
        RuleSpec(
            .m08, .indeterminate,
            RuleText(
                "API-forced edit", flagged: "The old spec cannot run on new code",
                benign: "A rename. Use the manual mapping (ID-7)"
            ),
            scope: scope, pattern: .cells(CellConstraint(.oldVersionOld, .any), CellConstraint(.oldVersionNew, .dnc))
        ).bucket(.indeterminate).grouped(by: .oldVersionNew).prd("any→D (R10 DNC)"),
        RuleSpec(
            .m09, .suspicious,
            RuleText("Modified test red at head", flagged: "It ships failing", benign: "A TDD red step"),
            scope: scope, pattern: .cells(CellConstraint(.newVersionNew, .red))
        ).pendingInCommitReview(true)
            .bucket(.redOrSilencedAtHead)
            .grouped(by: .newVersionNew)
            .prd("new version: R11 R (reads R11 only)"),
        RuleSpec(
            .m10, .verify,
            RuleText(
                "Behaviour change; new spec unverifiable on old code",
                flagged: "The old spec fails on the new code, and the new spec needs new API",
                benign: "The most common shape of an intended change"
            ),
            scope: scope, pattern: versions(.pass, .red, .dnc, .pass)
        ).bucket(.discriminate).grouped(by: .oldVersionNew).prd("P→R; D→P"),
        RuleSpec(
            .m11, .uninformative,
            RuleText("Extended to new API", flagged: "No before-evidence for the new version", benign: "—"),
            scope: scope, pattern: versions(.pass, .pass, .dnc, .pass)
        ).bucket(.noBeforeEvidence).grouped(by: .newVersionOld).prd("P→P; D→P"),
    ]
}
