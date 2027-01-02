import Foundation

/// FI-5 and NZ-4 (E50): the rule document, generated from the table and FI-5's enumeration.
/// `docs/rules.md` is this text; a test keeps it current, and `td-review rules` prints it.
public enum RuleDocument {
    /// FI-5, NZ-4: the whole of `docs/rules.md`, ending in a newline.
    public static func markdown(table: RuleTable, enumeration: EnumerationReport) -> String {
        var lines = [
            "# Rule table (generated)",
            "",
            "Generated from `Sources/TDReviewCore/Rules/` by `td-review rules`. `RuleDocumentTests` checks that this",
            "file is current; rewrite it with `TD_REVIEW_WRITE_RULES_DOC=1 swift test --filter RuleDocument`.",
            "Decisions E34–E50, E127, E133, E144, E147 and E155 in `docs/execution-decisions.md` explain the",
            "semantics.",
            "",
        ]
        lines += key() + readSets() + evaluation() + catalogue(table) + texts(table)
        lines += enumerationSection(enumeration)
        return lines.joined(separator: "\n") + "\n"
    }

    /// E136: the notation, for a reader who looks up one rule.
    static func key() -> [String] {
        let text = """
            ## How to read this

            - **R00, R01, R10, R11** are the four runs, or cells. The first digit is the code and the second the tests:
              0 is old, 1 is new. So R01 is the old code with the new tests.
            - **P** is a pass, **R** (red) a failure of any kind, **R@A** one at a check in the test itself, and **D** a
              test that doesn't compile there. **any** is P or R. Other results have their own names, such as SKIPPED.
            - **→** goes from the old code to the new: `P→R` passed on the old code and fails on the new.
            - **;** separates the two versions of an edited test, the old one first. With `P→R; R→P` the old version
              passes on the old code and fails on the new (R00→R10), and the new version does the reverse (R01→R11).
              What follows a second **;** is how the test was edited.
            - **Level** says how much attention a finding needs, from `most-suspicious` to `neutral`.
            - **Requires** is what a run must be able to tell for the rule to be used. **TQ-1 bucket** is where the
              report's "Test quality" line counts the test. **Group cell** is the run whose result decides which
              findings are alike enough to share one line. **M1** says whether the rule is on in this version.
            - Codes such as FI-1, §7.7 and E36 point to the design document and the decisions.

            """
        return text.components(separatedBy: "\n")
    }

    static func readSets() -> [String] {
        var lines = ["## Cells each class reads (§7.7)", "", "| Class | Cells | New-code cells (U7) |", "|---|---|---|"]
        for changeClass in ChangeClass.allCases {
            let cells = ClassReads.readSet(changeClass).map(\.rawValue).joined(separator: ", ")
            let newCode = ClassReads.newCode(changeClass).map(\.rawValue).joined(separator: ", ")
            lines.append("| \(changeClass.rawValue) | \(cells) | \(newCode) |")
        }
        return lines + [""]
    }

    static func evaluation() -> [String] {
        [
            "## Evaluation (FI-1, FI-2, FI-3; E36, E37, E100)",
            "",
            "- A constraint on a cell matches, mismatches (the cell is green or red and rejected) or stops "
                + "(anything else",
            "  the rule does not name). In one alternative a failed fact, then a mismatch, beats a stop.",
            "- `any` matches P or R only. D (DNC(unit)) and the declared outcomes match only where a rule names "
                + "them; a",
            "  D or declared cell that a matched rule names reads as a mismatch for every other rule.",
            "- XFAIL, a known issue that happened, says that the test passed. Where no cell the row reads is PASS or",
            "  XPASS, it matches P and `any` in every rule but \(withoutKnownIssues), and is a mismatch",
            "  wherever it doesn't match.",
            "- Every matched rule is recorded. Rules the gate stopped leave one `gate` finding naming the cells; "
                + "H1 names",
            "  HARNESS-INCOMPATIBLE and INFRA cells; B1 is recorded on every row under EX-13.",
            "- The primary is the highest level, then the lowest rule ID (natural order: prefix, number, suffix), "
                + "unless a",
            "  stopped rule could reach a strictly more severe level: then the row is Indeterminate "
                + "(B1, H1 or `gate`); among",
            "  those, a `gate` finding naming a cell of an arm whose head build failed comes after B1 and "
                + "before H1.",
            "- A rule that yields to another is not recorded where the other one matches: U2 and S3 yield to S5 "
                + "(E133).",
            "  Where the other one is stopped, it is left out and the gate finding doesn't name its cells.",
            "- Of the X rules, X6 alone judges a test whose whole target was removed (E155). It reads no cell, so it "
                + "holds at",
            "  every tier and under B1.",
            "- A capability flag that is false, a randomised row (S4, S5) or a missing run input removes the rules "
                + "that need",
            "  it: they neither match nor stop (NO-4). Under B1, alternatives reading R00 or R01 are removed.",
            "",
        ]
    }

    /// E127: `U1, N1, …`, in table order.
    private static var withoutKnownIssues: String {
        RuleTableValidator.withoutKnownIssues.sorted().map(\.rawValue).joined(separator: ", ")
    }

    static func catalogue(_ table: RuleTable) -> [String] {
        var lines = [
            "## Rules",
            "",
            "Every rule is unmeasured: SM-1 has not run, so no level is demoted by measurement yet (NZ-4).",
            "",
            "| ID | Level | Scope | Cells (§7.7) | Requires | TQ-1 bucket | Group cell | M1 |",
            "|---|---|---|---|---|---|---|---|",
        ]
        for spec in table.specs {
            var level = spec.level.rawValue
            for escalation in spec.escalations {
                level += "; \(escalation.level.rawValue) if \(escalation.condition.rawValue)"
            }
            if spec.pendingInCommitReview {
                level += " (pending in commit review)"
            }
            let requires = spec.requires.isEmpty ? "—" : spec.requires.map(\.rawValue).joined(separator: ", ")
            let cells = spec.prdCells.replacingPipes
            lines.append(
                "| \(spec.id.rawValue) | \(level) | \(scope(spec.scope)) | \(cells) | \(requires) | "
                    + "\(spec.bucket?.rawValue ?? "—") | \(groupCell(spec)) | \(status(spec.id)) |"
            )
        }
        return lines + [""]
    }

    static func texts(_ table: RuleTable) -> [String] {
        var lines = ["## Texts (verbatim §7.7, FI-6)", ""]
        for spec in table.specs {
            let other = spec.text.titleBesideUnprovenTest.map { title in
                " Or, beside a new test that shows no change (E140): \(title)."
            } ?? ""
            lines.append("- **\(spec.id.rawValue) \(spec.text.title).**\(other) Why flagged: \(spec.text.whyFlagged) "
                + "Why benign: \(spec.text.whyBenign)")
        }
        return lines + [""]
    }

    static func enumerationSection(_ report: EnumerationReport) -> [String] {
        var lines = [
            "## FI-5 enumeration",
            "",
            "\(report.evaluations) evaluations: every class's read cells over \(EnumerationSpace.atoms.count) outcomes "
                + "(\(EnumerationSpace.atoms.map(\.label).joined(separator: ", "))), crossed with tiers 0–2, three "
                + "capability profiles (full, lossy, no failure site), B1 on and off, the randomised flag "
                + "(Support-affected), Modified edit kinds, the cross-row facts of New, Dropped and Silenced rows, and "
                + "a known issue not seen on the old code (New, Modified (looser) and Support-affected).",
            "",
            "### Z1 set",
            "",
        ]
        lines += report.z1Tuples.isEmpty ? ["None: no combination reaches Z1."] : report.z1Tuples.map { "- \($0)" }
        lines += [
            "", "### Unnamed D or declared cells (for PRD review)", "",
            "Tier 2, full channel, B1 off: tuples whose D or declared cell no rule names, so the row reads "
                + "Indeterminate. Counted over the enumeration's outcomes.",
            "", "| Class | Stopping cells | Tuples |", "|---|---|---|",
        ]
        lines += report.unnamed.map { "| \($0.changeClass.rawValue) | \($0.cells) | \($0.tuples) |" }
        lines += ["", "### Rules recorded together", ""]
        lines += report.coFiring.map { "- \($0.first.rawValue) + \($0.second.rawValue)" }
        lines += ["", "### Invariant violations", ""]
        lines += report.violations.isEmpty ? ["None."] : report.violations.map { "- \($0)" }
        return lines
    }

    static func scope(_ scope: RuleScope) -> String {
        switch scope {
        case .rows(let classes): classes.map(\.rawValue).joined(separator: ", ")
        case .allRows: "every row"
        case .baseBroken: "every row under EX-13"
        case .catchAll: "rows no rule matches"
        case .hunks: "one row per hunk"
        case .annotation: "FLAKY or UNCONFIRMED rows"
        case .run(let condition): "run: \(condition.rawValue)"
        }
    }

    static func groupCell(_ spec: RuleSpec) -> String {
        guard let slot = spec.groupSlot, let changeClass = spec.scope.classes.first else {
            return "—"
        }
        return ClassReads.arms(slot, for: changeClass).map(\.rawValue).joined(separator: ", ")
    }

    /// The rule's M1 status (§16, E50).
    public static func status(_ rule: RuleID) -> String {
        switch rule {
        case .c1a, .c1b, .c05: "disabled: coverage not collected (M1)"
        case .c04: "static arm; coverage arm disabled (M1)"
        case .x1r: "needs static linkage (WL-1)"
        case .n03, .x03: "raise needs static linkage (WL-1)"
        default: "on"
        }
    }
}

private extension String {
    /// Pipes escaped for a Markdown table cell.
    var replacingPipes: String {
        split(separator: "|", omittingEmptySubsequences: false).joined(separator: "\\|")
    }
}
