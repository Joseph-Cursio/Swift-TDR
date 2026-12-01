extension PRReportSchema {
    /// Verdicts, findings and their links (FI-1, FI-6, WL-1, NZ-1).
    static var findings: [String: JSONValue] {
        let rule = Schema.cases(RuleID.self)
        let level = Schema.cases(VerdictLevel.self)
        let keys = Schema.array(Schema.ref("TestKey"))
        return [
            "HunkLink": Schema.object("A row's link to a hunk (WL-1).", [
                "hunk": .required(Schema.ref("HunkRef")),
                "link": .required(Schema.cases(LinkMethod.self)),
                "sides": .required(Schema.array(Schema.cases(Revision.self))),
                "symbols": .required(Schema.array(Schema.string)),
            ]),
            "WhereToLook": Schema.object("A where-to-look entry (FI-6, WL-1).", [
                "kind": .required(Schema.oneOf(WhereToLook.kinds)),
                "hunk": .optional(Schema.ref("HunkRef")),
                "link": .optional(Schema.cases(LinkMethod.self)),
                "path": .optional(Schema.string),
            ]),
            "Finding": Schema.object("A finding (FI-6): every one has why_flagged and why_benign.", [
                "rule": .required(rule),
                "level": .required(level),
                "title": .required(Schema.string),
                "why_flagged": .required(Schema.string),
                "why_benign": .required(Schema.string),
                "evidence": .required(Schema.array(Schema.object("A cell the finding rests on.", [
                    "arm": .required(Schema.cases(Arm.self)),
                    "outcome": .required(Schema.string),
                ]))),
                "links": .required(Schema.object("Replacement and split rows (X1r, D2).", [
                    "replacement": .required(keys),
                    "split": .required(keys),
                ])),
                "where_to_look": .required(Schema.array(Schema.ref("WhereToLook"))),
                "reason": .optional(Schema.string),
                "stopped": .required(Schema.array(Schema.object("A rule the gate stopped (E36).", [
                    "rule": .required(rule),
                    "cells": .required(Schema.array(Schema.cases(Arm.self))),
                ]))),
                "escalation": .optional(Schema.string),
                "annotations": .required(Schema.array(Schema.string)),
            ]),
            "Verdict": Schema.object("The findings engine's verdict on a row (FI-1, FI-10).", [
                "primary": .required(rule),
                "level": .required(level),
                "counts_in_k": .required(Schema.boolean),
                "group": .optional(Schema.string),
                "annotations": .required(Schema.array(Schema.string)),
                "links": .required(Schema.array(Schema.ref("HunkLink"))),
                "findings": .required(Schema.array(Schema.ref("Finding"))),
            ]),
            "Group": Schema.object("An NZ-1 group: rows whose primaries share a cause.", [
                "id": .required(Schema.string),
                "rule": .required(rule),
                "level": .required(level),
                "key_kind": .required(Schema.oneOf(FindingClusterer.keyKinds)),
                "key_text": .required(Schema.string),
                "members": .required(Schema.array(Schema.object("A group member: identity and class (D2).", [
                    "id": .required(Schema.ref("TestKey")),
                    "class": .required(Schema.cases(ChangeClass.self)),
                ]))),
            ]),
            "RunFinding": Schema.object("A run-level finding (C2, C3, C4, CR1).", [
                "rule": .required(rule),
                "level": .required(level),
                "title": .required(Schema.string),
                "why_flagged": .required(Schema.string),
                "why_benign": .required(Schema.string),
                "evidence": .optional(Schema.string),
                "members": .required(keys),
            ]),
        ]
    }
}
