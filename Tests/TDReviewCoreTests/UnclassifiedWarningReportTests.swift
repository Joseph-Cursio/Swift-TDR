import Foundation
@testable import TDReviewCore
import Testing

/// E99 (amends D24): `td-review pr`'s text report and Markdown comment shorten the IN-6 warning as
/// `td-review classify`'s text does, naming three paths; the JSON keeps every path.
@Suite("E99: td-review pr's text and comment shorten the IN-6 warning; the JSON keeps it whole")
struct UnclassifiedWarningReportTests {
    private static let paths = [
        "Sources/Lib/Lib.docc/A.md", "Sources/Lib/Lib.docc/B.md", "Sources/Lib/Lib.docc/C.md",
        "Sources/Lib/Lib.docc/D.md", "Sources/Lib/Lib.docc/E.md",
    ]

    private static let shortened = "5 changed path(s) not classified (IN-6): Sources/Lib/Lib.docc/A.md, "
        + "Sources/Lib/Lib.docc/B.md, Sources/Lib/Lib.docc/C.md, … (2 more, listed as other in --format json's "
        + "changed_paths)"

    /// A report whose changed paths are `paths`, all `other`, with the classification's IN-6 warning
    /// and one other warning; `findings: false` drops the findings engine's report.
    private static func report(_ paths: [String] = paths, findings: Bool = true) throws -> MatrixReport {
        var report = try ReportFixture.report([FindingsFixture.row(.unchanged, [.r00: .pass, .r11: .pass])])
        report.changedPaths = paths.map { ChangedPath(path: $0, change: .modified, pathClass: .other, module: nil) }
        report.warnings = [ClassificationDisclosures.unclassifiedWarning(paths), "key collides after tie-breaking: x"]
        if !findings {
            report.findings = nil
            report.linkage = nil
        }
        return report
    }

    @Test("The text report names three paths and counts the rest, with or without findings", arguments: [true, false])
    func text(findings: Bool) throws {
        let text = MatrixRenderer.text(try Self.report(findings: findings), all: false)
        #expect(text.contains("warning: " + Self.shortened + "\n"))
        #expect(!text.contains("Sources/Lib/Lib.docc/D.md"))
        #expect(text.contains("warning: key collides after tie-breaking: x\n"))
    }

    @Test("The comment names three paths too, inside its fenced warnings block")
    func markdown() throws {
        let text = MarkdownComment.render(try Self.report())
        let block = "**Warnings**\n\n```text\n" + Self.shortened + "\nkey collides after tie-breaking: x\n```"
        #expect(text.contains(block))
        #expect(!text.contains("Sources/Lib/Lib.docc/D.md"))
    }

    @Test("The JSON keeps the whole warning and every changed path")
    func json() throws {
        let report = try Self.report()
        let document = PRReportDocument(report)
        #expect(document.header.warnings.first == ClassificationDisclosures.unclassifiedWarning(Self.paths))
        let json = try #require(String(bytes: try MatrixRenderer.json(report), encoding: .utf8))
        #expect(json.contains("Sources/Lib/Lib.docc/E.md"))
    }

    @Test("Three paths or fewer are printed whole, and a warning not built from the other paths is untouched")
    func whole() throws {
        let three = Array(Self.paths.prefix(3))
        let text = MatrixRenderer.text(try Self.report(three), all: false)
        #expect(text.contains("warning: " + ClassificationDisclosures.unclassifiedWarning(three) + "\n"))
        var stale = try Self.report()
        stale.changedPaths.removeLast()
        #expect(MatrixRenderer.shownWarnings(stale).first == ClassificationDisclosures.unclassifiedWarning(Self.paths))
    }

    @Test("NFR-14: hostile paths in a shortened warning stay inside the fence")
    func hostile() throws {
        let hostile = "Sources/Lib/a|b`c``d<script>x</script> @octocat **bold** </details>\n```\n| x |.md"
        let hostilePaths = [hostile, "Sources/Lib/b.md", "Sources/Lib/c.md", "Sources/Lib/d.md"]
        let text = MarkdownComment.render(try Self.report(hostilePaths))
        MarkdownEscapingTests.expectWellFormed(text, "hostile IN-6 path")
        for line in MarkdownInspection.outsideFences(text) {
            let bare = MarkdownInspection.withoutCode(line)
            #expect(!bare.contains("@octocat"), "\(line)")
            #expect(!bare.contains("script"), "\(line)")
        }
    }

    @Test("The new template carries no deny-listed wording (FI-9)")
    func denyList() {
        #expect(DenyList.violations(in: Self.shortened).isEmpty)
        #expect(DenyList.violations(in: ClassificationDisclosures.listedInJSON).isEmpty)
    }
}
