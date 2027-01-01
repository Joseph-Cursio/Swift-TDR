extension PRReportSchema {
    /// Rows, cells, outcomes and issue evidence (§6.4, §6.5, NO-2).
    static var cells: [String: JSONValue] {
        let cell = Schema.ref("Cell")
        return [
            "Outcome": Schema.object("A §6.5 outcome; payload fields only where the kind carries them.", [
                "kind": .required(Schema.oneOf(Outcome.kinds)),
                "site": .optional(Schema.cases(FailureSite.self)),
                "raw": .optional(Schema.string),
                "reason": .optional(Schema.string),
                "failures": .optional(Schema.count),
                "runs": .optional(Schema.count),
            ]),
            "IssueLocation": Schema.object("A source location.", [
                "path": .required(Schema.string),
                "line": .required(Schema.count),
                "column": .optional(Schema.count),
            ]),
            "Issue": Schema.object("One issue recorded against a cell (NO-2).", [
                "location": .optional(Schema.ref("IssueLocation")),
                "message": .required(Schema.string),
                "details": .required(Schema.array(Schema.string)),
                "site": .optional(Schema.cases(FailureSite.self)),
                "stack_frames": .optional(Schema.array(Schema.string)),
                "provenance": .required(Schema.cases(Provenance.self)),
            ]),
            "Cell": Schema.object(Self.cellDescription, cellProperties(full: false)),
            "FullRunCell": Schema.object("The pure partner's full-run cell (EX-6).", cellProperties(full: true)),
            "RowFacts": Schema.object(Self.rowFactsDescription, [
                "direction": .optional(Schema.cases(AssertionDirection.self)),
                "flags": .required(Schema.array(Schema.cases(RowFlag.self))),
                "links": .required(Schema.array(Schema.object("A link to another row (D2).", [
                    "kind": .required(Schema.cases(RowLink.Kind.self)),
                    "target": .required(Schema.ref("TestKey")),
                ]))),
                "support_causes": .required(Schema.array(Schema.object("A support change (CL-2).", [
                    "kind": .required(Schema.cases(SupportCause.Kind.self)),
                    "path": .required(Schema.string),
                ]))),
                "trial_budgets": .required(Schema.array(Schema.optionalCount)),
                "silence_markers": .required(Schema.array(Schema.string)),
                // CL-3, E143: what was edited, `expected 150 → 0`.
                "reasons": .required(Schema.array(Schema.string)),
            ]),
            "TestMatch": Schema.object("ID-6: how the base test was matched to the head test (ID-5).", [
                "method": .required(Schema.cases(TestMatch.Method.self)),
                "score": .required(Schema.number),
                "threshold": .required(Schema.number),
            ]),
            "Row": Schema.object("One matrix row: identity, class, facts, the four cells and the verdict.", [
                "id": .required(Schema.ref("TestKey")),
                "base_id": .optional(Schema.ref("TestKey")),
                "head_id": .optional(Schema.ref("TestKey")),
                "class": .required(Schema.cases(ChangeClass.self)),
                "framework": .required(Schema.string),
                "file": .required(Schema.string),
                // E143: the line of `file` on which the test starts.
                "line": .optional(Schema.count),
                "changes_outcome": .required(Schema.boolean),
                "repeated": .required(Schema.boolean),
                "selection_dependent": .required(Schema.boolean),
                "facts": .required(Schema.ref("RowFacts")),
                // ID-6: every match shows its method, score and threshold; New and Dropped rows have none.
                "match": .optional(Schema.ref("TestMatch")),
                // ID-4: the static case delta's annotation, `1 case added (static)`.
                "case_delta": .optional(Schema.string),
                "cells": .required(Schema.object(
                    "Every arm's cell, keyed by arm.",
                    Dictionary(uniqueKeysWithValues: Arm.allCases.map { ($0.rawValue, SchemaProperty.required(cell)) })
                )),
                "verdict": .optional(Schema.ref("Verdict")),
            ]),
        ]
    }

    /// E106: the flag `folded-helper` (1.5) marks a test whose body includes its suite's assertion helpers.
    static let rowFactsDescription = "Static row facts (§11.2, CL-3, D2, D9). The flag folded-helper (1.5, E106) "
        + "marks a test whose body includes an assertion helper of its own suite."

    /// EX-6, E92: a `run: selection` cell is the partner's cell for a row its hybrid ran, also when the
    /// partner's own tree did not rebuild and its arm entry therefore carries no `selection`.
    static let cellDescription = "One arm's cell for a row. run: selection is a pure arm's cell for a row its "
        + "hybrid partner ran (EX-6): the cell of its rerun of that selection, or, when its own test tree did not "
        + "rebuild to rerun it, an INFRA cell saying so, and its arm entry then has no selection (E92)."

    private static func cellProperties(full: Bool) -> [String: SchemaProperty] {
        var properties: [String: SchemaProperty] = [
            "outcome": .required(Schema.ref("Outcome")),
            "label": .required(Schema.string),
            "provenance": .required(Schema.cases(Provenance.self)),
            "issues": .required(Schema.array(Schema.ref("Issue"))),
            "log": .optional(Schema.string),
            // WL-6: outcome cells never come from a coverage run.
            "instrumented": .required(Schema.alwaysFalse),
        ]
        if !full {
            properties["run"] = .required(Schema.cases(CellRun.self))
            properties["full_run"] = .optional(Schema.ref("FullRunCell"))
        }
        return properties
    }
}
