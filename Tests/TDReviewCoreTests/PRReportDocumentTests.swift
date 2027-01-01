import Foundation
@testable import TDReviewCore
import Testing

/// RP-5 (E53): `td-review pr --format json` is a versioned document with a published schema; every
/// output validates, the schema is generated and committed, and Appendix A's document is golden.
@Suite("RP-5: the PR report document and its schema")
struct PRReportDocumentTests {
    static let root = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    static let schemaPath = root.appending(path: "docs/schema/td-review-pr.schema.json")
    static let goldenPath = root.appending(path: "docs/conformance/ledger-pr42-m1.json")

    static func json(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test("docs/schema/td-review-pr.schema.json is current (rewrite: TD_REVIEW_WRITE_SCHEMA=1)")
    func schemaFile() throws {
        let data = try PRReportSchema.json()
        if ProcessInfo.processInfo.environment["TD_REVIEW_WRITE_SCHEMA"] == "1" {
            try data.write(to: Self.schemaPath)
        }
        let committed = try Data(contentsOf: Self.schemaPath)
        #expect(committed == data, """
            the schema changed: if it removes, renames or retypes anything, bump the major \
            PRReportDocument.currentSchemaVersion; if it only adds, bump the minor (RP-5, E53). \
            Then TD_REVIEW_WRITE_SCHEMA=1 TD_REVIEW_WRITE_GOLDEN=1 swift test --filter PRReportDocument
            """)
    }

    @Test("The schema uses only the supported subset, closes every object and references every definition")
    func schemaWellFormed() throws {
        let validator = try SchemaValidator.standard()
        #expect(validator.schemaProblems().isEmpty, "\(validator.schemaProblems())")
        let schema = try Self.json(try PRReportSchema.json())
        #expect(schema["$id"] as? String == "urn:td-review:schema:pr-report:\(PRReportDocument.currentSchemaVersion)")
    }

    @Test("Every report validates: the golden, the kitchen sink, no findings and each FI-9 variant", arguments: 0..<32)
    func validates(_ index: Int) throws {
        let reports = try DocumentFixture.all()
        guard index < reports.count else {
            return
        }
        let (name, report) = reports[index]
        let errors = try SchemaValidator.standard().errors(in: try MatrixRenderer.json(report))
        #expect(errors.isEmpty, "\(name): \(errors.prefix(10))")
    }

    @Test("Every report is covered by `validates`")
    func validatesCoversAll() throws {
        #expect(try DocumentFixture.all().count <= 32)
    }

    @Test("Appendix A's document is golden (rewrite: TD_REVIEW_WRITE_GOLDEN=1 swift test --filter PRReportDocument)")
    func golden() throws {
        let data = try MatrixRenderer.json(try LedgerGoldenTests.report()) + Data("\n".utf8)
        if ProcessInfo.processInfo.environment["TD_REVIEW_WRITE_GOLDEN"] == "1" {
            try data.write(to: Self.goldenPath)
        }
        let committed = try Data(contentsOf: Self.goldenPath)
        #expect(committed == data, "stale: TD_REVIEW_WRITE_GOLDEN=1 swift test --filter PRReportDocument")
    }

    @Test("Appendix A's document: version, lead, rows by key, all four cells, hunks in the hunk view's order")
    func goldenContent() throws {
        let document = PRReportDocument(try LedgerGoldenTests.report())
        #expect(document.schemaVersion == "1.12")
        #expect(document.lead?.view == .table)
        #expect(document.rows.count == 215)
        #expect(document.rows.map(\.id) == document.rows.map(\.id).sorted())
        #expect(document.rows.allSatisfy { Set($0.cells.keys) == ["R00", "R01", "R10", "R11"] })
        #expect(document.hunks.map(\.id) == [
            "Sources/Ledger/Formatter.swift:88-95", "Sources/Ledger/Money.swift:12-19",
            "Sources/Ledger/Money.swift:41-58", "Sources/Ledger/Exchange.swift:1-30",
            "Sources/Ledger/Money.swift:102-110",
        ])
        let rounding = try #require(document.hunks.first { $0.id.hasSuffix("41-58") })
        #expect(rounding.evidence.map(\.rule) == [.x1r, .n01])
        #expect(rounding.evidence.allSatisfy { $0.instrument == "behavior" && $0.links == ["static"] })
        #expect(document.hunks.last?.level == nil)
        #expect(document.hunks.last?.evidence.isEmpty == true)
        let truncates = try #require(document.rows.first { $0.id == LedgerFixture.truncates })
        #expect(truncates.verdict?.findings.first?.links.replacement == [LedgerFixture.roundsNegative])
        #expect(truncates.cells["R10"]?.label == "FAIL@A")
    }

    @Test("NO-2: every FAIL cell of Appendix A's committed document has a location and a message")
    func goldenFailEvidence() throws {
        let document = try Self.json(try Data(contentsOf: Self.goldenPath))
        let rows = try #require(document["rows"] as? [[String: Any]])
        var failing = 0
        for row in rows {
            let cells = try #require(row["cells"] as? [String: [String: Any]])
            for (arm, cell) in cells.sorted(by: { $0.key < $1.key }) {
                guard (cell["outcome"] as? [String: Any])?["kind"] as? String == "FAIL" else {
                    continue
                }
                failing += 1
                let issues = cell["issues"] as? [[String: Any]] ?? []
                #expect(!issues.isEmpty, "\(arm) of \(row["id"] ?? "?") has no evidence")
                #expect(issues.allSatisfy { issue in
                    issue["location"] != nil && !((issue["message"] as? String) ?? "").isEmpty
                }, "\(arm) of \(row["id"] ?? "?")")
            }
        }
        #expect(failing == 3)
        let truncates = try #require(PRReportDocument(try LedgerGoldenTests.report()).rows.first {
            $0.id == LedgerFixture.truncates
        })
        // A.5's evidence for the dropped test's R10 cell.
        let legacy = IssueLocation(path: "Tests/LedgerTests/LegacyTests.swift", line: 27)
        #expect(truncates.cells["R10"]?.issues.first?.location == legacy)
    }

    @Test("The JSON is snake_case, keeps arm keys, leaves absent optionals out and is byte-identical across runs")
    func encoding() throws {
        let report = try DocumentFixture.report()
        let first = try MatrixRenderer.json(report)
        #expect(first == (try MatrixRenderer.json(report)))
        let text = try #require(String(bytes: first, encoding: .utf8))
        #expect(text.contains("\"schema_version\" : \"1.12\""))
        #expect(text.contains("\"suite_path\""))
        #expect(text.contains("\"R00\""))
        #expect(!text.contains("\"suitePath\""))
        #expect(DocumentEncoding.snakeCase("isolatedReruns") == "isolated_reruns")
        #expect(DocumentEncoding.snakeCase("s4Excluded") == "s4_excluded")
        #expect(DocumentEncoding.snakeCase("R11") == "R11")
    }

    @Test("Absent optionals are left out: the only nulls are unknown trial budgets")
    func nulls() throws {
        let data = try MatrixRenderer.json(try DocumentFixture.report())
        let document = try JSONDecoder().decode(JSONNode.self, from: data)
        var nullPaths: [String] = []
        func visit(_ node: JSONNode, _ path: String) {
            switch node {
            case .null: nullPaths.append(path)
            case .array(let values): values.forEach { visit($0, path) }
            case .object(let members): members.forEach { visit($0.value, "\(path).\($0.key)") }
            default: break
            }
        }
        visit(document, "$")
        #expect(!nullPaths.isEmpty)
        #expect(nullPaths.allSatisfy { $0.hasSuffix(".trial_budgets") }, "\(nullPaths)")
    }

    @Test("Every optional property in the schema appears in at least one validated document")
    func optionalCoverage() throws {
        let coverage = SchemaCoverage(validator: try SchemaValidator.standard())
        var present: Set<String> = []
        for (_, report) in try DocumentFixture.all() {
            present.formUnion(try coverage.presentProperties(in: try MatrixRenderer.json(report)))
        }
        let missing = coverage.optionalProperties().subtracting(present).sorted()
        #expect(missing.isEmpty, "never written: \(missing)")
    }

    @Test("Groups name each member's class, and a D2 collision's other row does not inherit the group")
    func collisionGroups() throws {
        // Two dropped rows fail on one message and group (X1); a New row shares one's key.
        let rows = ["a()", "b()"].map { name in
            FindingsFixture.withIssue(
                FindingsFixture.row(.dropped, [.r00: .pass, .r10: DocumentFixture.failA], name: name), .r10, "boom"
            )
        } + [FindingsFixture.row(.new, [.r01: .pass, .r11: .pass], name: "a()")]
        let report = try ReportFixture.report(rows)
        let group = try #require(report.findings?.groups.first)
        #expect(group.members.map(\.changeClass) == [.dropped, .dropped])
        let newRow = try #require(report.rows.first { $0.changeClass == .new })
        #expect(newRow.verdict?.group == nil)
        let document = PRReportDocument(report)
        #expect(document.groups.first?.members.map(\.class) == [.dropped, .dropped])
    }

    @Test("FI-6: a finding without why_flagged or why_benign fails validation")
    func findingTexts() throws {
        let validator = try SchemaValidator.standard()
        for field in ["why_flagged", "why_benign"] {
            var document = try Self.json(try MatrixRenderer.json(try LedgerGoldenTests.report()))
            var rows = try #require(document["rows"] as? [[String: Any]])
            var verdict = try #require(rows[0]["verdict"] as? [String: Any])
            var findings = try #require(verdict["findings"] as? [[String: Any]])
            findings[0][field] = nil
            verdict["findings"] = findings
            rows[0]["verdict"] = verdict
            document["rows"] = rows
            let errors = try validator.errors(in: try JSONSerialization.data(withJSONObject: document))
            #expect(errors.contains { $0.hasSuffix("missing required \(field)") }, "\(errors)")
        }
    }

    @Test("The validator rejects an extra property, a wrong type, a value outside an enum and a missing arm")
    func validatorRejects() throws {
        let validator = try SchemaValidator.standard()
        let good = try Self.json(try MatrixRenderer.json(try DocumentFixture.report()))
        func errors(_ change: (inout [String: Any]) throws -> Void) throws -> [String] {
            var document = good
            try change(&document)
            return try validator.errors(in: try JSONSerialization.data(withJSONObject: document))
        }
        #expect(try errors { _ in }.isEmpty)
        #expect(try errors { $0["score"] = 1 }.contains("$: unexpected property score"))
        #expect(try errors { $0["schema_version"] = "2.0" }.contains { $0.hasPrefix("$.schema_version:") })
        #expect(try errors { document in
            var header = try #require(document["header"] as? [String: Any])
            header["tier"] = "two"
            document["header"] = header
        }.contains { $0.hasPrefix("$.header.tier: expected integer") })
        #expect(try errors { document in
            var rows = try #require(document["rows"] as? [[String: Any]])
            var cells = try #require(rows[0]["cells"] as? [String: Any])
            cells["R01"] = nil
            rows[0]["cells"] = cells
            document["rows"] = rows
        }.contains { $0.hasSuffix("missing required R01") })
        #expect(try errors { document in
            var rows = try #require(document["rows"] as? [[String: Any]])
            rows[0]["class"] = "renamed"
            document["rows"] = rows
        }.contains { $0.contains(".class: \"renamed\" is not one of the allowed values") })
    }

    @Test("Enum lists are complete: outcome kinds, where-to-look kinds")
    func enumLists() {
        #expect(Set(OutcomeSamples.all.map(\.kind)) == Set(Outcome.kinds))
        #expect(Outcome.kinds.count == OutcomeSamples.caseCount)
        let hunk = HunkID(path: "A.swift", start: 1, end: 1)
        let entries: [WhereToLook] = [
            .hunk(hunk, .static), .diagnosticHunk(hunk), .supportFile("S.swift"), .helperFile("H.swift"),
            .noChangedSymbolReferenced, .diagnosticsNameNoChangedSymbol, .linkageNotBuilt,
        ]
        #expect(entries.map { PRReportDocument.WhereToLookEntry($0).kind } == WhereToLook.kinds)
    }

    @Test("TQ-5, TK-10: no property in the schema names a score, grade, weight, trust level or percentage")
    func noScore() throws {
        let schema = try JSONDecoder().decode(JSONNode.self, from: try PRReportSchema.json())
        var names: [String] = []
        func visit(_ node: JSONNode, _ path: String) {
            switch node {
            case .array(let values):
                values.forEach { visit($0, path) }

            case .object(let members):
                for (key, value) in members {
                    if path.hasSuffix("/properties") { names.append("\(path)/\(key)") }
                    visit(value, "\(path)/\(key)")
                }

            default:
                break
            }
        }
        visit(schema, "#")
        // ID-6 (E64): a match's own similarity score is one matcher's figure for one row, not an
        // aggregate of evidence, and the PRD names the field.
        let allowed = ["#/$defs/TestMatch/properties/score"]
        for word in ["score", "grade", "weight", "trust", "percent", "rank"] {
            let hits = names.filter { $0.split(separator: "/").last?.lowercased().contains(word) == true }
            #expect(!hits.contains { !allowed.contains($0) }, "\(word): \(hits)")
        }
        #expect(names.contains("#/$defs/TestMatch/properties/score"))
    }
}
