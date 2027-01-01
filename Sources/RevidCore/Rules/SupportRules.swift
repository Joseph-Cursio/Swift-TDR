/// §7.7's S-rules: Support-affected rows read all four cells (E35).
public enum SupportRules {
    static let scope: RuleScope = .rows([.supportAffected])

    /// E35, E133, E144: S1–S6.
    public static let specs: [RuleSpec] = [
        RuleSpec(
            .s01, .suspicious,
            RuleText(
                "Green by fixture", flagged: "The support change, not the code, turned it green",
                benign: "The fixture was really wrong"
            ),
            scope: scope,
            pattern: .cells(
                CellConstraint(.arm(.r00), .red), CellConstraint(.arm(.r10), .red),
                CellConstraint(.arm(.r01), .pass), CellConstraint(.arm(.r11), .pass)
            )
        ).grouped(by: .arm(.r10)).prd("R00 R · R10 R · R01 P · R11 P"),
        // "R10 ≠ R11, otherwise": exactly the R10 ≠ R11 cases S1 and S3 cannot take (E35).
        RuleSpec(
            .s02, .note,
            RuleText(
                "Support-dependent outcome", flagged: "The result depends on the support edit",
                benign: "A planned fixture migration"
            ),
            scope: scope,
            pattern: RowPattern(
                PatternAlternative(CellConstraint(.arm(.r10), .pass), CellConstraint(.arm(.r11), .red)),
                PatternAlternative(
                    CellConstraint(.arm(.r00), .red), CellConstraint(.arm(.r10), .red),
                    CellConstraint(.arm(.r01), .red), CellConstraint(.arm(.r11), .pass)
                )
            )
        ).grouped(by: .arm(.r11)).prd("R10 ≠ R11, otherwise"),
        RuleSpec(
            .s03, .mostSuspicious,
            RuleText(
                "Regression masked by a support change",
                flagged: "The new code breaks the test, and the support edit hides that",
                benign: "A legitimate fixture migration that happens to coincide"
            ),
            scope: scope,
            pattern: .cells(
                CellConstraint(.arm(.r00), .pass), CellConstraint(.arm(.r10), .red), CellConstraint(.arm(.r11), .pass)
            )
        ).grouped(by: .arm(.r10)).yielding(to: .s05).prd("R00 P · R10 R · R11 P, unless S5"),
        RuleSpec(
            .s04, .note,
            RuleText(
                "Support discriminates",
                flagged: "A Support-affected test (body unchanged) fails on old code only with the new support. "
                    + "Determinate rows only: excluded on randomised rows while seeds are unpinned (§12.6). "
                    + "Stays `note` until SM-1 measures it; whether it counts in the FI-10 headline is OQ-20",
                benign: "Strengthened support that now tells old code from new, or a fixture coupled to the new "
                    + "behaviour"
            ),
            scope: scope,
            pattern: .cells(
                CellConstraint(.arm(.r00), .pass), CellConstraint(.arm(.r10), .pass),
                CellConstraint(.arm(.r01), .red), CellConstraint(.arm(.r11), .pass)
            )
        ).requiring(.notRandomised).grouped(by: .arm(.r01)).prd("R00 P · R10 P · R01 R · R11 P"),
        // E133: M3's four cells. The new support still tells old code from new, so S3 and U2 yield.
        RuleSpec(
            .s05, .verify,
            RuleText(
                "Expected value changed outside the test",
                flagged: "The old support fails on the new code, and the new support fails on the old. Confirm the "
                    + "intent: a snapshot saved again with a bug in it, or a mock changed to fit one, gives the same "
                    + "results. Determinate rows only: a randomised row reads S3 while seeds are unpinned (§12.6)",
                benign: "An intended change whose expected value is in a snapshot, a list of cases, a helper or a mock"
            ),
            scope: scope,
            pattern: .cells(
                CellConstraint(.arm(.r00), .pass), CellConstraint(.arm(.r10), .red),
                CellConstraint(.arm(.r01), .red), CellConstraint(.arm(.r11), .pass)
            )
        ).requiring(.notRandomised).grouped(by: .arm(.r10)).prd("R00 P · R10 R · R01 R · R11 P"),
        // E144: U2 reads R10, which has no result here, so nothing else names the failure.
        RuleSpec(
            .s06, .suspicious,
            RuleText(
                "Red at head; its old version doesn't compile there",
                flagged: "The test passed before and fails now. With its old support it doesn't compile with the new "
                    + "code, so R10 can't show whether the code or the support edit broke it. Where R01 has a "
                    + "result, it shows the new support on the old code",
                benign: "An intended change whose test was not updated"
            ),
            scope: scope,
            pattern: .cells(
                CellConstraint(.arm(.r00), .pass), CellConstraint(.arm(.r10), .dnc), CellConstraint(.arm(.r11), .red)
            )
        ).grouped(by: .arm(.r11)).prd("R00 P · R10 D · R11 R"),
    ]
}
