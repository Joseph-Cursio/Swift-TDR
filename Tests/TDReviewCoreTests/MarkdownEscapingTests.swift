import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture
private typealias Inspect = MarkdownInspection

private let failA = Outcome.fail(site: .assertion)

/// NFR-14 and the comment's structure (E56): every report renders balanced sections and
/// seven-column rows, and hostile user text never leaves code.
@Suite("RP-4: the comment's structure and escaping")
struct MarkdownEscapingTests {
    @Test("Every report renders balanced sections and seven-column rows, and trips no deny-listed phrase")
    func wellFormed() throws {
        for (name, report) in try DocumentFixture.all() {
            let text = MarkdownComment.render(report)
            Self.expectWellFormed(text, name)
            #expect(DenyList.violations(in: text).isEmpty, "\(name): \(DenyList.violations(in: text))")
        }
    }

    @Test("NFR-14: hostile test names, messages, warnings, B1 reasons and E100 head details stay inside code")
    func escaping() throws {
        let hostile = "a|b`c``d<script>x</script> @octocat #1 **bold** [l](u) </details>\n| x |"
        let hunk = Fixture.hunk("Sources/Lib/@octocat <script>|`x`.swift", 1, 2)
        var rows = [
            Fixture.withIssue(Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: hostile), .r11, hostile),
            // N3 on an unclaimed hunk escalates, and its escalation names the hunk's path.
            Fixture.row(.new, [.r01: .pass, .r11: .pass], name: "n()"),
            Fixture.row(.dropped, [.r00: .pass, .r10: .harnessIncompatible(reason: hostile)], name: "h()"),
        ]
        rows += (0..<3).map { index in
            Fixture.withIssue(
                Fixture.row(.unchanged, [.r00: .pass, .r11: .dncUnit], name: "g\(index)()"), .r11, hostile
            )
        }
        let context = Fixture.context(linkage: Fixture.linkage([hostile: [hunk], "n()": [hunk]]))
        var report = try ReportFixture.report(rows, context: context)
        report.warnings = [hostile, "```\n" + hostile]
        var broken = try ReportFixture.report(rows, context: Fixture.context(baseBroken: hostile))
        broken.warnings = [hostile]
        // E100: a hostile R11 status detail and diagnostic, with findings and without (MatrixRenderer's
        // headline lines would reach the comment as prose there).
        let headArms = HeadFailureFixture.driftArms(
            detail: hostile,
            diagnostics: [IssueEvidence(location: IssueLocation(path: hostile, line: 1), message: hostile)]
        )
        let head = try ReportFixture.report(
            [HeadFailureFixture.driftRow("s()")], context: HeadFailureFixture.context(headArms)
        )
        var headPlain = head
        headPlain.findings = nil
        #expect(MarkdownComment.render(headPlain).contains("**Head build failed (R11 build-failed):** ```a|b`c``d"))
        let summaries = MarkdownCommentTests.summaries(MarkdownComment.render(report))
        let summary = try #require(summaries.first { $0.hasPrefix("U2 ") })
        #expect(summary.contains("<code>LibTests.S/a|b`c``d&lt;script&gt;x&lt;/script&gt; @octocat"))
        let escalated = try #require(report.rows.first { $0.key.name == "n()" }?.verdict?.primaryFinding)
        #expect(escalated.escalation?.contains("@octocat") == true)
        #expect(MarkdownComment.render(report).contains("```HARNESS-INCOMPATIBLE(a\\|b`c``d"))
        let cases = [
            ("hostile", report), ("hostile B1", broken), ("hostile head", head),
            ("hostile head, no findings", headPlain),
        ]
        for (name, rendered) in cases {
            let text = MarkdownComment.render(rendered)
            Self.expectWellFormed(text, name)
            for line in Inspect.outsideFences(text) {
                let bare = Inspect.withoutCode(line)
                #expect(!bare.contains("@octocat"), "\(name): \(line)")
                #expect(!bare.contains("script"), "\(name): \(line)")
                let tags = ["<details><summary>", "</summary>", "</details>", "<sub>", "</sub>"]
                let untagged = tags.reduce(bare) { $0.replacingOccurrences(of: $1, with: "") }
                #expect(!untagged.contains("<"), "\(name): \(line)")
            }
        }
    }

    /// Sections open and close on lines of their own, every table row has seven cells, and the
    /// fenced blocks close.
    static func expectWellFormed(_ text: String, _ name: String) {
        let lines = text.components(separatedBy: "\n")
        let opened = lines.count { $0.hasPrefix("<details>") }
        let closed = lines.count { $0 == "</details>" }
        #expect(opened == closed, "\(name)")
        let closers = Inspect.outsideFences(text).count { Inspect.withoutCode($0).contains("</details>") }
        #expect(closers == closed, "\(name)")
        for row in Inspect.tableLines(text) {
            #expect(Inspect.unescapedPipes(row) == 8, "\(name): \(row)")
        }
        // E94: a timed report's comment ends with its timing block, after the footer.
        let footed = TimingStrip.markdown(text)
        #expect(footed.hasSuffix("</sub>\n"), "\(name): an unclosed fence would swallow the footer")
        #expect(footed == text || text.hasSuffix("</details>\n"), "\(name): the timing block comes last")
    }
}
