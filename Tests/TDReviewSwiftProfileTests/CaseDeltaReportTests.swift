import Foundation
import TDReviewCore
import Testing

/// ID-4: v1 gives one row per parameterised test, annotated with the static case delta, and the
/// annotation reaches `td-review classify`'s text and `td-review pr`'s row (E65). No case-level outcome is
/// claimed: the row's cells are the parameterised test's.
@Suite("ID-4: inserting a first case gives one row annotated with the static case delta")
struct CaseDeltaReportTests {
    private static let path = "Tests/AppTests/T.swift"

    private static func source(_ arguments: String) -> String {
        "import Testing\nstruct S {\n@Test(arguments: \(arguments)) func f(n: Int) { #expect(n >= 0) }\n}\n"
    }

    private static let header = ClassificationHeader(
        base: "3f1c2ab", baseSelection: "merge-base", head: "7a44e10", headSelection: "HEAD", packagePath: ".",
        toolVersion: "0.1.0-dev", profile: "swift", profileVersion: "0.1.0-dev"
    )

    private static func classify() -> ClassificationResult {
        RevisionPairFixture.classifyFile(path, base: source("[1, 2]"), head: source("[0, 1, 2]"))
    }

    @Test("[1, 2] → [0, 1, 2] is one row, annotated \"1 case added (static)\" in the classify text")
    func classifyText() throws {
        let result = Self.classify()
        #expect(result.rows.count == 1)
        let row = try RevisionPairFixture.row("AppTests.S/f(n:)", in: result)
        #expect(row.caseDelta == .counted(added: 1, removed: 0))
        #expect(row.caseDelta?.annotation == "1 case added (static)")
        let text = ClassificationRenderer.text(result: result, header: Self.header, all: true)
        #expect(text.contains("1 case added (static)"))
        #expect(!text.contains("x: 0"), "no case-level row")
    }

    @Test("The PR row carries the delta: MatrixBuilder keeps it and the document writes case_delta")
    func prRow() throws {
        let result = Self.classify()
        let rows = MatrixBuilder(tier: .two, arms: []).rows(for: result)
        #expect(rows.count == 1)
        #expect(rows.first?.caseDelta == .counted(added: 1, removed: 0))
        #expect(rows.first?.match?.method == .key)
        let report = MatrixReport(
            header: Self.header, tier: .two,
            headline: MatrixHeadline(baseBroken: nil, changed: 0, total: rows.count, held: 0),
            rows: rows, arms: [], repetition: RepetitionProtocol(runs: 1, repeatedRows: 0),
            controls: [], changedPaths: result.changedPaths, disclosures: [], warnings: []
        )
        let document = PRReportDocument(report)
        #expect(document.rows.map(\.caseDelta) == ["1 case added (static)"])
        #expect(document.rows.first?.match == TestMatch(method: .key, score: 1, threshold: 1))
        let data = try MatrixRenderer.json(report)
        let text = try #require(String(bytes: data, encoding: .utf8))
        #expect(text.contains("\"case_delta\" : \"1 case added (static)\""))
        #expect(MatrixRenderer.text(report, all: true).contains("1 case added (static)"))
    }
}
