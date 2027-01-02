/// §7.7 "Dropped and silenced": R00 → R10 on the base test tree (E35).
public enum RemovedRules {
    static let scope: RuleScope = .rows([.dropped, .silenced])

    /// E35: X1, X1r and X2–X5; E155: X6, which alone judges a test whose target the head no longer has.
    public static let specs: [RuleSpec] = [
        RuleSpec(
            .x01, .mostSuspicious,
            RuleText(
                "Deleted (silenced) instead of fixed", flagged: "A guarantee that would now fail was removed",
                benign: "A feature was removed on purpose. Needs a stated reason"
            ).besideUnprovenTest("Old check now fails; a new test of the same code doesn't show the change"),
            scope: scope, pattern: .cells(CellConstraint(.old, .pass), CellConstraint(.new, .red))
        ).when(.replacement(false), .targetIsRemoved(false)).grouped(by: .new).prd("P→R, no replacement link"),
        RuleSpec(
            .x1r, .suspicious,
            RuleText(
                "Replaced; confirm intent", flagged: "The old spec fails, and a new spec covers the same code",
                benign: "A deliberate behaviour change with its replacement spec (rows linked)"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .pass), CellConstraint(.new, .red))
        ).when(.replacement(true), .targetIsRemoved(false))
            .requiring(.linkage)
            .grouped(by: .new)
            .prd("P→R, and an N1/N6/M3/M5/M10 row (or a split link) links to a hunk the dropped test links to"),
        RuleSpec(
            .x02, .note,
            RuleText(
                "Redundant removal",
                flagged: "Coverage lost, though the behaviour holds. A removal in a test-only PR is how a later "
                    + "behaviour change gets laundered",
                benign: "A duplicate or merged test"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .pass), CellConstraint(.new, .pass))
        ).when(.targetIsRemoved(false))
            .escalating(.testOnlyPR, to: .suspicious)
            .escalating(.switchedOff, to: .suspicious)
            .prd("P→P"),
        RuleSpec(
            .x03, .note,
            RuleText(
                "Removed with its API", flagged: "The API and its test left together",
                benign: "A deliberate deprecation"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .pass), CellConstraint(.new, .dnc))
        ).when(.targetIsRemoved(false))
            .escalating(.diagnosticHunksUnlinked, to: .suspicious)
            .grouped(by: .new)
            .prd("P→D"),
        RuleSpec(
            .x04, .note,
            RuleText(
                "Removed a failing test", flagged: "Why was it red on base?", benign: "Long broken or quarantined"
            ),
            scope: scope, pattern: .cells(CellConstraint(.old, .red), CellConstraint(.new, .any))
        ).when(.targetIsRemoved(false)).grouped(by: .old).prd("R→any"),
        RuleSpec(
            .x05, .suspicious,
            RuleText(
                "Silenced, not executable here", flagged: "The guarantee is silenced and cannot be checked",
                benign: "An environment-gated test"
            ),
            scope: .rows([.silenced]),
            pattern: RowPattern(
                PatternAlternative(CellConstraint(.old, .skipped)), PatternAlternative(CellConstraint(.new, .skipped))
            )
        ).when(.targetIsRemoved(false))
            .requiring(.reportsSkipped)
            .prd("Silenced; R00 or R10 SKIPPED in this environment"),
        RuleSpec(
            .x06, .suspicious,
            RuleText(
                "Its test target was removed",
                flagged: "The new code no longer has the target that the old test was in, so the old test can't be run "
                    + "on it to see whether it would fail now",
                benign: "The target was renamed or merged, or what it tested was removed on purpose. Needs a stated "
                    + "reason"
            ),
            scope: scope, pattern: RowPattern(PatternAlternative())
        ).when(.targetIsRemoved(true)).prd("The new code no longer has the test's target, whatever the cells"),
    ]
}
