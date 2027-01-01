import Foundation

/// RP-5 (E53): the JSON Schema of ``PRReportDocument``, generated from code so its enums are the
/// Swift cases. `docs/schema/td-review-pr.schema.json` is this document, checked byte for byte by a
/// test; `td-review schema` prints it.
public enum PRReportSchema {
    /// The schema's identifier, carrying the document's schema version.
    public static let id = "urn:td-review:schema:pr-report:\(PRReportDocument.currentSchemaVersion)"

    /// The schema document.
    public static var document: JSONValue {
        var root = Schema.object(
            "td-review pr --format json (RP-5). Breaking changes bump the major schema_version; "
                + "additions bump the minor.",
            [
                "schema_version": SchemaProperty.required(.object([
                    "type": .string("string"), "enum": .array([.string(PRReportDocument.currentSchemaVersion)]),
                ])),
                "header": SchemaProperty.required(Schema.ref("Header")),
                "headline": SchemaProperty.required(Schema.ref("Headline")),
                "lead": SchemaProperty.optional(Schema.ref("Lead")),
                "test_quality": SchemaProperty.optional(Schema.ref("TestQuality")),
                "run_findings": SchemaProperty.required(Schema.array(Schema.ref("RunFinding"))),
                "groups": SchemaProperty.required(Schema.array(Schema.ref("Group"))),
                "rows": SchemaProperty.required(Schema.array(Schema.ref("Row"))),
                "hunks": SchemaProperty.required(Schema.array(Schema.ref("Hunk"))),
                "changed_paths": SchemaProperty.required(Schema.array(Schema.ref("ChangedPath"))),
                // NFR-1, E94: the separate timing block; absent when nothing was measured.
                "timing": SchemaProperty.optional(Schema.ref("Timing")),
            ]
        )
        guard case .object(var members) = root else {
            return root
        }
        members["$schema"] = .string("https://json-schema.org/draft/2020-12/schema")
        members["$id"] = .string(id)
        members["title"] = .string("TD-Review PR report")
        members["$defs"] = .object(definitions)
        root = .object(members)
        return root
    }

    /// Every definition, by name.
    static var definitions: [String: JSONValue] {
        identity.merging(cells) { first, _ in first }
            .merging(findings) { first, _ in first }
            .merging(hunks) { first, _ in first }
            .merging(header) { first, _ in first }
            .merging(summary) { first, _ in first }
            .merging(timing) { first, _ in first }
    }

    /// The schema as JSON, keys sorted (NFR-1), ending in a newline.
    public static func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(document) + Data("\n".utf8)
    }
}
