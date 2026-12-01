extension PRReportSchema {
    /// Test identity and the shared small shapes.
    static var identity: [String: JSONValue] {
        [
            "TestKey": Schema.object("A test's identity (ID-1, ID-2).", [
                "module": .required(Schema.string),
                "suite_path": .required(Schema.array(Schema.string)),
                "name": .required(Schema.string),
                "case_key": .optional(Schema.string),
                "tie_breaker_file": .optional(Schema.string),
            ]),
            "LevelCount": Schema.object("A count of rows at one level.", [
                "level": .required(Schema.cases(VerdictLevel.self)),
                "count": .required(Schema.count),
            ]),
            "LineSpan": Schema.object("Lines start through end, 1-based.", [
                "start": .required(Schema.count),
                "end": .required(Schema.count),
            ]),
            "Symbol": Schema.object("A changed symbol (§11.1 changed_symbols).", [
                "name": .required(Schema.string),
                "container": .optional(Schema.string),
                "display": .required(Schema.string),
                "kind": .required(Schema.string),
            ]),
            "HunkRef": Schema.object("A production hunk named by a link or a where-to-look entry (CL-7).", [
                "id": .required(Schema.string),
                "path": .required(Schema.string),
                "start": .required(Schema.count),
                "end": .required(Schema.count),
                "removed": .required(Schema.boolean),
            ]),
            "ChangedPath": Schema.object("A changed path and its class (IN-6).", [
                "path": .required(Schema.string),
                "change": .required(Schema.cases(ChangedPath.Change.self)),
                "path_class": .required(Schema.cases(PathClass.self)),
                "module": .optional(Schema.string),
                "dependent_test_modules": .required(Schema.array(Schema.string)),
            ]),
        ]
    }
}
