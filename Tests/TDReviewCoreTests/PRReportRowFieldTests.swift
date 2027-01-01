import Foundation
@testable import TDReviewCore
import Testing

/// The PR document's per-cell and per-row fields from the M1 P0 sweep: WL-6's `instrumented`
/// (E63), ID-6's `match` (E64) and ID-4's `case_delta` (E65), each validated by the schema.
@Suite("WL-6, ID-6, ID-4: instrumented, match and case_delta in the PR document")
struct PRReportRowFieldTests {
    /// Every cell object in `document`: each row's cells and their full-run cells.
    static func cellObjects(_ document: JSONNode) -> [[String: JSONNode]] {
        let rows = document.object?["rows"].flatMap { node -> [JSONNode]? in
            if case .array(let rows) = node { rows } else { nil }
        } ?? []
        return rows.flatMap { row -> [[String: JSONNode]] in
            let cells = row.object?["cells"]?.object?.values.compactMap(\.object) ?? []
            return cells + cells.compactMap { $0["full_run"]?.object }
        }
    }

    @Test("WL-6: every outcome cell and full-run cell carries instrumented: false", arguments: 0..<32)
    func outcomeCellsNotInstrumented(_ index: Int) throws {
        let reports = try DocumentFixture.all()
        guard index < reports.count else {
            return
        }
        let data = try MatrixRenderer.json(reports[index].report)
        let cells = Self.cellObjects(try JSONDecoder().decode(JSONNode.self, from: data))
        #expect(!cells.isEmpty)
        #expect(cells.allSatisfy { $0["instrumented"] == .bool(false) }, "\(reports[index].name)")
    }

    @Test("WL-6: the kitchen sink reaches a full-run cell, and the schema rejects instrumented: true")
    func instrumentedRejected() throws {
        let data = try MatrixRenderer.json(try DocumentFixture.report())
        let cells = Self.cellObjects(try JSONDecoder().decode(JSONNode.self, from: data))
        #expect(cells.contains { $0["outcome"] != nil && $0["run"] == nil }, "no full-run cell reached")
        var document = try PRReportDocumentTests.json(data)
        var rows = try #require(document["rows"] as? [[String: Any]])
        var cells0 = try #require(rows[0]["cells"] as? [String: Any])
        var cell = try #require(cells0["R00"] as? [String: Any])
        cell["instrumented"] = true
        cells0["R00"] = cell
        rows[0]["cells"] = cells0
        document["rows"] = rows
        let errors = try SchemaValidator.standard().errors(in: try JSONSerialization.data(withJSONObject: document))
        #expect(errors.contains { $0.contains(".instrumented: true is not one of the allowed values") }, "\(errors)")
    }

    @Test("ID-6: every matched row shows method, score and threshold; New and Dropped rows have none")
    func matchShown() throws {
        let document = try PRReportDocumentTests.json(try MatrixRenderer.json(try LedgerGoldenTests.report()))
        let rows = try #require(document["rows"] as? [[String: Any]])
        #expect(rows.count == 215)
        for row in rows {
            let unmatched = ["new", "dropped"].contains(row["class"] as? String ?? "")
            let match = row["match"] as? [String: Any]
            #expect((match == nil) == unmatched)
            if let match {
                #expect(match.keys.sorted() == ["method", "score", "threshold"])
            }
        }
        let schema = try SchemaValidator.standard()
        let row = try #require(schema.definitions["Row"]?.object?["properties"]?.object)
        #expect(row["match"] == .object(["$ref": .string("#/$defs/TestMatch")]))
        let match = try #require(schema.definitions["TestMatch"]?.object)
        #expect(match["required"]?.strings == ["method", "score", "threshold"])
        let methods = match["properties"]?.object?["method"]?.object?["enum"]?.strings
        #expect(methods == ["identical-body", "key", "manual", "similarity"])
    }

    @Test("ID-6: a key-matched row and an identical-body rename validate and keep their match")
    func identicalBodyMatchValidates() throws {
        var renamed = FindingsFixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "renamed()")
        renamed.baseKey = FindingsFixture.key("oldName()")
        renamed.match = TestMatch(method: .identicalBody, score: 1, threshold: 1)
        var kept = FindingsFixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "kept()")
        kept.match = TestMatch(method: .key, score: 1, threshold: 1)
        let report = try ReportFixture.report([renamed, kept], context: FindingsFixture.context())
        let data = try MatrixRenderer.json(report)
        #expect(try SchemaValidator.standard().errors(in: data).isEmpty)
        let document = PRReportDocument(report)
        #expect(document.rows.first { $0.id == renamed.key }?.match?.method == .identicalBody)
        #expect(document.rows.first { $0.id == kept.key }?.match == TestMatch(method: .key, score: 1, threshold: 1))
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(text.contains("\"method\" : \"identical-body\""))
    }

    @Test("ID-4: the case delta reaches the row's case_delta, the terminal table and the comment")
    func caseDelta() throws {
        let cells: [Arm: Outcome] = [.r00: .pass, .r10: .pass, .r01: .pass, .r11: .pass]
        var row = FindingsFixture.row(.modifiedInput, cells, name: "f(n:)")
        row.caseDelta = .counted(added: 1, removed: 0)
        row.match = TestMatch(method: .key, score: 1, threshold: 1)
        let report = try ReportFixture.report([row], context: FindingsFixture.context())
        let data = try MatrixRenderer.json(report)
        #expect(try SchemaValidator.standard().errors(in: data).isEmpty)
        let rows = try #require(try PRReportDocumentTests.json(data)["rows"] as? [[String: Any]])
        #expect(rows.map { $0["case_delta"] as? String } == ["1 case added (static)"])
        let tableRow = FindingTableRenderer.lines(report, all: false).first { $0.contains("f(n:)") }
        #expect(tableRow?.contains("1 case added (static)") == true)
        #expect(MarkdownComment.render(report).contains("1 case added (static)"))
        var plain = report
        plain.findings = nil
        #expect(MatrixRenderer.text(plain, all: true).contains("modified-input; 1 case added (static)"))
    }
}
