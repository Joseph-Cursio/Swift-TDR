/// §7.7's S-rules: Support-affected rows read all four cells (E35).
public enum SupportRules {
    static let scope: RuleScope = .rows([.supportAffected])

    /// E35: S1–S4.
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
        ).grouped(by: .arm(.r10)).prd("R00 P · R10 R · R11 P"),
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
    ]
}
