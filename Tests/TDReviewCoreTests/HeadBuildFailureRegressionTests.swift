import Foundation
@testable import TDReviewCore
import Testing

private typealias Head = HeadFailureFixture

/// E100 from the M0 real-repository run (open item 5): a reduced swift-custom-dump #166, whose head
/// manifest calls `treatAllWarnings(as:)` under `#if compiler(>=6.4)` while declaring tools version 6.1,
/// with synthetic arms: package-level drift makes both hybrids HARNESS-INCOMPATIBLE and R11 is
/// build-failed.
@Suite("Real-repository run: custom-dump #166's head that did not build")
struct HeadBuildFailureRegressionTests {
    private static let names = ["a()", "b()", "c()", "d()"]

    private static func key(_ name: String) -> TestKey {
        TestKey(module: "CustomDumpTests", suitePath: ["S"], name: name)
    }

    private static func classified(_ name: String, _ changeClass: ChangeClass) -> ClassifiedRow {
        ClassifiedRow(
            key: key(name), baseKey: key(name), headKey: changeClass == .dropped ? nil : key(name),
            changeClass: changeClass, framework: "swift-testing", file: "Tests/CustomDumpTests/S.swift"
        )
    }

    private static func passing(_ names: [String]) -> [TestRunResult] {
        names.map { name in
            TestRunResult(
                key: key(name), runnerID: "CustomDumpTests.S/\(name)", file: nil, cell: CellResult(outcome: .pass)
            )
        }
    }

    /// The matrix, findings and report of the reduced run, built as the pipeline builds them.
    static func report() throws -> MatrixReport {
        var arms = Head.context(Head.driftArms()).arms
        arms[0].tests = passing(names + ["gone()"])
        arms[3].buildLog = "Package.swift:56:8: error: 'treatAllWarnings(as:_:)' is unavailable"
        let builder = MatrixBuilder(tier: .two, arms: arms)
        let classification = ClassificationResult(
            rows: names.map { classified($0, .supportAffected) } + [classified("gone()", .dropped)],
            changedPaths: [], disclosures: [], warnings: []
        )
        let rows = builder.rows(for: classification)
        #expect(builder.repeatRequests(rows).isEmpty)
        var context = FindingsContext(
            tier: .two, arms: arms, capabilities: [FindingsFixture.swiftTesting], baseBroken: builder.baseBroken(rows)
        )
        context.linkage = .notBuilt("not run")
        let outcome = FindingsEngine(table: try RuleTable.standard(), context: context).evaluate(rows)
        var report = MatrixReport(
            header: ReportFixture.header, tier: .two, headline: builder.headline(rows),
            rows: outcome.rows.sorted { $0.key < $1.key }, arms: arms,
            repetition: RepetitionProtocol(runs: 3, repeatedRows: 0), controls: [], changedPaths: [],
            disclosures: [], warnings: []
        )
        report.findings = outcome.report
        report.headline.changed = outcome.report.changed
        report.linkage = context.linkage
        return report
    }

    @Test("The text's first lines are the head line and its diagnostic; one ×4 R11 DNC(target) group; no k line")
    func text() throws {
        let report = try Self.report()
        #expect(report.headline.headBroken?.arms == [.r11])
        #expect(report.headline.changed == nil)
        let text = MatrixRenderer.text(report, all: false)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(Array(lines.prefix(2)) == [
            HeadBuildFailureRenderingTests.headLine, HeadBuildFailureRenderingTests.diagnosticLine,
        ])
        #expect(text.contains("×4 R11 DNC(target)"))
        #expect(!text.contains("change outcome between old and new code"))
        #expect(text.contains(HeadBuildFailureRenderingTests.leadLine))
        let groups = try #require(report.findings?.groups)
        #expect(groups.map(\.keyText) == ["R11 DNC(target)"])
        // The dropped row reads R00 and R10 only: H1 names the drift, and its target was not deleted.
        let gone = try #require(report.rows.first { $0.key.name == "gone()" }?.verdict)
        #expect(gone.primary == .h01)
        #expect(report.findings?.removedTargetRows == 0)
        #expect(!text.contains("deleted test targets"))
        #expect(DenyList.violations(in: text).isEmpty)
    }

    @Test("The JSON has head_broken and no changed, and two renders are byte-identical (NFR-1)")
    func json() throws {
        let first = try MatrixRenderer.json(try Self.report())
        let second = try MatrixRenderer.json(try Self.report())
        #expect(first == second)
        let text = MatrixRenderer.text(try Self.report(), all: true)
        #expect(text == MatrixRenderer.text(try Self.report(), all: true))
        let document = try PRReportDocumentTests.json(first)
        let headline = try #require(document["headline"] as? [String: Any])
        #expect(headline["head_broken"] as? String == "Package.swift does not build")
        #expect(headline["changed"] == nil)
        #expect((document["lead"] as? [String: Any])?["head_broken"] as? Bool == true)
        #expect(try SchemaValidator.standard().errors(in: first).isEmpty)
    }

    @Test("EX-5: a failed head build requests no repeats, as under B1; with R11 ran the same row is repeated")
    func noRepeats() {
        let classification = ClassificationResult(
            rows: [Self.classified("a()", .supportAffected)], changedPaths: [], disclosures: [], warnings: []
        )
        // EX-5 (b): R01's red hybrid cell would be repeated with its R00 partner.
        var arms = Head.blockedArms()
        arms[0].tests = Self.passing(["a()"])
        arms[1].tests = [
            TestRunResult(
                key: Self.key("a()"), runnerID: "CustomDumpTests.S/a()", file: nil,
                cell: CellResult(outcome: .fail(site: .assertion))
            ),
        ]
        let broken = MatrixBuilder(tier: .two, arms: arms)
        #expect(broken.repeatRequests(broken.rows(for: classification)).isEmpty)
        arms[2] = ArmResult(arm: .r10, status: .ran, tests: Self.passing(["a()"]))
        arms[3] = ArmResult(arm: .r11, status: .ran, tests: Self.passing(["a()"]))
        let built = MatrixBuilder(tier: .two, arms: arms)
        #expect(!built.repeatRequests(built.rows(for: classification)).isEmpty)
    }
}
