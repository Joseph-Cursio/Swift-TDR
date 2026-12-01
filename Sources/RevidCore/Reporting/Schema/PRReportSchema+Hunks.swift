extension PRReportSchema {
    /// Production hunks and their evidence items (CL-7, WL-4, TK-7).
    static var hunks: [String: JSONValue] {
        [
            "EvidenceItem": Schema.object("One evidence item on a hunk; M1 has the behavior instrument only.", [
                "instrument": .required(Schema.oneOf(["behavior"])),
                "row": .required(Schema.ref("TestKey")),
                "class": .required(Schema.cases(ChangeClass.self)),
                "rule": .required(Schema.cases(RuleID.self)),
                "level": .required(Schema.cases(VerdictLevel.self)),
                "counts_in_k": .required(Schema.boolean),
                "links": .required(Schema.array(Schema.oneOf(LinkMethod.allCases.map(\.rawValue) + ["diagnostic"]))),
                "provenance": .required(Schema.cases(Provenance.self)),
            ]),
            "Hunk": Schema.object("A production hunk with its symbols and evidence items (WL-4).", [
                "id": .required(Schema.string),
                "path": .required(Schema.string),
                "start": .required(Schema.count),
                "end": .required(Schema.count),
                "removed": .required(Schema.boolean),
                "module": .optional(Schema.string),
                "change": .required(Schema.cases(ChangedPath.Change.self)),
                "pre_image": .optional(Schema.ref("LineSpan")),
                "post_image": .optional(Schema.ref("LineSpan")),
                "deleted_lines": .required(Schema.array(Schema.ref("LineSpan"))),
                "added_lines": .required(Schema.array(Schema.ref("LineSpan"))),
                "base_symbols": .required(Schema.array(Schema.ref("Symbol"))),
                "head_symbols": .required(Schema.array(Schema.ref("Symbol"))),
                "level": .optional(Schema.cases(VerdictLevel.self)),
                "evidence": .required(Schema.array(Schema.ref("EvidenceItem"))),
            ]),
        ]
    }
}
