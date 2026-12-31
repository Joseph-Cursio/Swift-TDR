/// §7.7 "Cross-cutting and run-level". These rules have no "Why flagged" column: their
/// `whyFlagged` is the Condition text (E34).
public enum CrossCuttingRules {
    /// E34: the coverage, run-level and row-level cross-cutting rules.
    public static let specs: [RuleSpec] = coverage + run + rows

    static let coverage: [RuleSpec] = [
        RuleSpec(
            .c1a, .note,
            RuleText(
                "Unexercised change",
                flagged: "A changed hunk with lines no test executes. One aggregated row per hunk. Deleted hunks use "
                    + "base-side coverage (needs coverage)",
                benign: "Logging, docs, dead code"
            ),
            scope: .hunks, pattern: .noCells
        ).requiring(.aggregateCoverage).prd("A changed hunk with lines no test executes"),
        RuleSpec(
            .c1b, .note,
            RuleText(
                "Exercised, no outcome changed",
                flagged: "Changed lines executed, but no linked row changes outcome (FI-10), and no N1/N6/M3/M5/M10 "
                    + "row links to this hunk; a hunk linked only to P→P or D→P (N2) rows fires",
                benign: "A pure refactor looks exactly like this"
            ),
            scope: .hunks, pattern: .noCells
        ).requiring(.aggregateCoverage).prd("Changed lines executed, but no linked row changes outcome"),
        RuleSpec(
            .c05, .note,
            RuleText(
                "Probable flake",
                flagged: "Only on rows already FLAKY or UNCONFIRMED: the test executes no changed line "
                    + "(DeFlaker-style)",
                benign: "Non-code inputs coverage cannot see (resources, macros, `@inlinable`, constants, manifests). "
                    + "It never overrides a determinate row. A stable flip that touches no covered change stays U2, "
                    + "and its where-to-look lists the changed non-code inputs. Not shown on randomised rows "
                    + "(NO-6, if built)"
            ),
            scope: .annotation, pattern: .noCells
        ).requiring(.perTestCoverage).prd("Only on rows already FLAKY or UNCONFIRMED"),
    ]

    static let run: [RuleSpec] = [
        RuleSpec(
            .c02, .suspicious,
            RuleText(
                "Test-only change moved outcomes", flagged: "No production diff, yet a test outcome moved",
                benign: "A support fix (S1/S2)"
            ),
            scope: .run(.testOnlyOutcomeMoved), pattern: .noCells
        ).prd("No production diff, yet a test outcome moved"),
        RuleSpec(
            .c03, .neutral,
            RuleText("Test-only PR", flagged: "No production diff", benign: "M2/M4/X1/X2 still apply"),
            scope: .run(.testOnly), pattern: .noCells
        ).prd("No production diff"),
        RuleSpec(
            .c04, .suspicious,
            RuleText(
                "Wide blast radius",
                flagged: "Flips in tests that execute no changed code (coverage) or that sit outside the touched "
                    + "modules (static), above a threshold",
                benign: "A shared core changed on purpose"
            ),
            scope: .run(.flipsOutsideTouchedModules), pattern: .noCells
        ).requiring(.moduleReach).prd(
            "Flips in tests that execute no changed code or that sit outside the touched modules"
        ),
        RuleSpec(
            .cr1, .note,
            RuleText(
                "Unreproduced crash", flagged: "A process crash that no isolated rerun reproduces",
                benign: "A concurrency defect, or harness instability. When the crashed process ran randomised rows "
                    + "(`randomised_inputs`): possibly input-dependent; the inputs of a trial that traps may not be "
                    + "recorded (NO-6, if built)"
            ),
            scope: .run(.unreproducedCrash), pattern: .noCells
        ).prd("A process crash that no isolated rerun reproduces"),
    ]

    static let rows: [RuleSpec] = [
        RuleSpec(
            .h01, .indeterminate,
            RuleText("Cannot compare", flagged: "An arm is HARNESS-INCOMPATIBLE or INFRA", benign: "—"),
            scope: .allRows, pattern: .cells(CellConstraint(.anyRead, .harnessOrInfra))
        ).prd("An arm is HARNESS-INCOMPATIBLE or INFRA"),
        RuleSpec(
            .b01, .indeterminate, RuleText("Base broken", flagged: "Broken base (EX-13)", benign: "—"),
            scope: .baseBroken, pattern: .noCells
        ).prd("Broken base (EX-13)"),
        RuleSpec(
            .z01, .note,
            RuleText(
                "Unclassified pattern", flagged: "No other rule matches (FI-5)",
                benign: "The published Z1 set lists the known tuples"
            ),
            scope: .catchAll, pattern: .noCells
        ).prd("No other rule matches (FI-5)"),
    ]
}
