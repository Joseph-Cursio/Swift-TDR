@testable import TDReviewCore
import Testing

/// D22: what a header prints of names that git or the pull request supplies.
@Suite("The commits' names in a report's header")
struct MatrixRendererHeaderTests {
    @Test("A branch name can hold characters that move or colour the text, and they are escaped (D22)", arguments: [
        false, true,
    ])
    func branchName(full: Bool) throws {
        var report = try LedgerGoldenTests.report()
        report.header.headSelection = "given: x\u{9B}31m\u{202E}y"
        let text = MatrixRenderer.text(report, all: false, fullProvenance: full)
        #expect(text.contains("(\"given: x\\302\\23331m\\342\\200\\256y\")\n"))
        let result = ClassificationResult(rows: [], changedPaths: [], disclosures: [], warnings: [])
        let classified = ClassificationRenderer.text(result: result, header: report.header, all: false)
        #expect(classified.contains("(\"given: x\\302\\23331m\\342\\200\\256y\")\n"))
        #expect(!text.contains("\u{9B}") && !classified.contains("\u{9B}"))
    }

    @Test("So can the name of a changed file in a warning, here and in the comment")
    func pathInWarning() throws {
        var report = try LedgerGoldenTests.report()
        let paths = [ChangedPath(path: "a\u{202E}\nb", change: .added, pathClass: .other, module: nil)]
        report.changedPaths = paths
        report.warnings = [ClassificationDisclosures.unclassifiedWarning(["a\u{202E}\nb"]), "it names \"x\\ty\""]
        for text in [MatrixRenderer.text(report, all: false), MarkdownComment.render(report)] {
            #expect(text.contains("\"1 changed path(s) not classified (IN-6): a\\342\\200\\256\\nb\"\n"))
            #expect(!text.contains("\u{202E}") && text.contains("it names \"x\\ty\"\n"))
        }
    }
}
