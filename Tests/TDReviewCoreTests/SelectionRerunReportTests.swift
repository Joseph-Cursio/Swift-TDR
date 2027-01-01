import Foundation
@testable import TDReviewCore
import Testing

/// E92 (EX-6): a pure arm's provenance line, the Markdown comment's provenance and the JSON arm entry
/// call a hybrid's selection run only when the arm ran it (``SelectionRerun``). A real run's R00 read
/// "selection run for R10: 358 test(s) (EX-6)" beside a header that said R00 ran no selection for it,
/// because its own tree did not rebuild after the swap back.
@Suite("A pure arm's selection rerun in the report (E92)")
struct SelectionRerunReportTests {
    private static let notRebuiltLine = "    no selection run for R01: R11 did not rebuild with its own test tree "
        + "written back, so its 1 selection test(s) read INFRA (EX-6)"

    /// The kitchen-sink report with R11's selection for R01 (`DocumentFixture`) given `outcome` per test;
    /// R00's fixture selection is dropped, so R11's is the only one.
    private static func report(selectionOutcome outcome: Outcome, status: ArmStatus = .ran) throws -> MatrixReport {
        var report = try DocumentFixture.report()
        report.arms = report.arms.map { arm in
            var arm = arm
            if arm.arm == .r00 {
                arm.selection = nil
            }
            return arm
        }
        let index = try #require(report.arms.firstIndex { $0.arm == .r11 })
        var r11 = report.arms[index]
        r11.status = status
        r11.selectionTests = (r11.selection?.keys ?? []).map { key in
            TestRunResult(key: key, runnerID: key.description, file: nil, cell: CellResult(outcome: outcome))
        }
        report.arms[index] = r11
        return report
    }

    private static func r11Entry(_ report: MatrixReport) throws -> PRReportDocument.ArmEntry {
        try #require(PRReportDocument(report).header.arms.first { $0.arm == .r11 })
    }

    @Test("E92: a partner whose own tree did not rebuild has no selection-run line, in the text or the comment")
    func notRebuilt() throws {
        let report = try Self.report(selectionOutcome: SelectionRerun.swapBackFailure(.r11))
        let provenance = MatrixRenderer.provenance(report)
        #expect(!provenance.contains("    selection run for R01: 1 test(s) (EX-6)"))
        #expect(provenance.contains(Self.notRebuiltLine))
        let comment = MarkdownComment.render(report)
        #expect(!comment.contains("selection run for R01: 1 test(s)"))
        #expect(comment.contains(MarkdownProvenance.unindented(Self.notRebuiltLine)))
        #expect(try Self.r11Entry(report).selection == nil)
        #expect(DenyList.violations(in: Self.notRebuiltLine).isEmpty)
        // The internal result keeps the selection: its INFRA cells are the rows' R11 cells (EX-6).
        #expect(report.arms.first { $0.arm == .r11 }?.selection != nil)
    }

    @Test("E92: a partner that ran the selection keeps the line and the JSON selection, INFRA afterwards included",
          arguments: [ArmStatus.ran, .infra])
    func ran(status: ArmStatus) throws {
        let report = try Self.report(selectionOutcome: .pass, status: status)
        let provenance = MatrixRenderer.provenance(report)
        #expect(provenance.contains("    selection run for R01: 1 test(s) (EX-6)"))
        #expect(!provenance.contains { $0.contains("no selection run") })
        let selection = try #require(report.arms.first { $0.arm == .r11 }?.selection)
        #expect(try Self.r11Entry(report).selection == selection)
    }

    @Test("E92: a selection with some cells from a run is a run, even when others read the same INFRA text")
    func mixedCellsRan() throws {
        var report = try Self.report(selectionOutcome: SelectionRerun.swapBackFailure(.r11))
        let index = try #require(report.arms.firstIndex { $0.arm == .r11 })
        let extra = TestKey(module: "LibTests", suitePath: [], name: "u()")
        report.arms[index].selection?.keys.append(extra)
        report.arms[index].selectionTests.append(
            TestRunResult(key: extra, runnerID: "u()", file: nil, cell: CellResult(outcome: .pass))
        )
        #expect(SelectionRerun(report.arms[index]).ranSelection != nil)
        #expect(MatrixRenderer.provenance(report).contains("    selection run for R01: 2 test(s) (EX-6)"))
    }

    @Test("E92: a not-rebuilt partner has run: selection INFRA cells and no arm selection, as the schema says")
    func notRebuiltCellsAndSchema() throws {
        let key = TestKey(module: "LibTests", suitePath: [], name: "n1()")
        let selection = SelectionSummary(hybrid: .r01, keys: [key], isFull: false)
        let full = TestRunResult(key: key, runnerID: "n1()", file: nil, cell: CellResult(outcome: .pass))
        var failed = full
        failed.cell = CellResult(outcome: SelectionRerun.swapBackFailure(.r11))
        let r11 = ArmResult(arm: .r11, status: .ran, tests: [full], selection: selection, selectionTests: [failed])
        let arms = [
            ArmResult(arm: .r00, status: .ran),
            ArmResult(arm: .r01, status: .ran, tests: [full], selection: selection),
            r11,
        ]
        let classified = ClassifiedRow(
            key: key, baseKey: nil, headKey: key, changeClass: .new, framework: "swift-testing", file: "T.swift"
        )
        let classification = ClassificationResult(rows: [classified], changedPaths: [], disclosures: [], warnings: [])
        let row = try #require(MatrixBuilder(tier: .one, arms: arms).rows(for: classification).first)
        let cell = try #require(row.cells.first { $0.arm == .r11 })
        let encoded = PRReportDocument.Cell(cell)
        #expect(encoded.run == .selection)
        #expect(encoded.outcome == SelectionRerun.swapBackFailure(.r11))
        #expect(PRReportDocument.ArmEntry(r11).selection == nil)
        // The document's two halves read together only by the schema's word on them.
        let cellDescription = try Self.description(PRReportSchema.definitions["Cell"])
        #expect(cellDescription.contains("run: selection"))
        #expect(cellDescription.contains("has no selection (E92)"))
        let arm = try #require(Self.properties(PRReportSchema.definitions["Arm"])["selection"])
        #expect(try Self.description(arm).contains("absent on a pure arm whose own test tree did not rebuild"))
    }

    private static func properties(_ value: JSONValue?) throws -> [String: JSONValue] {
        guard case .object(let members) = value, case .object(let properties) = members["properties"] else {
            throw SchemaShapeError()
        }
        return properties
    }

    private static func description(_ value: JSONValue?) throws -> String {
        guard case .object(let members) = value, case .string(let description) = members["description"] else {
            throw SchemaShapeError()
        }
        return description
    }

    private struct SchemaShapeError: Error {}

    @Test("E92: a hybrid's own selection stays in its JSON entry and prints no rerun line")
    func hybridOwnSelection() {
        let key = TestKey(module: "LibTests", suitePath: [], name: "t()")
        let selection = SelectionSummary(hybrid: .r01, keys: [key], isFull: false)
        let hybrid = ArmResult(arm: .r01, status: .ran, selection: selection)
        #expect(SelectionRerun(hybrid) == .noSelection)
        #expect(MatrixRenderer.selectionLine(hybrid) == nil)
        #expect(PRReportDocument.ArmEntry(hybrid).selection == selection)
    }
}
