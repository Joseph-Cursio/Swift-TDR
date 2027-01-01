import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture
private typealias Inspect = MarkdownInspection

private let failA = Outcome.fail(site: .assertion)

/// RP-4 (E56): the Markdown PR comment. Appendix A's rendering is golden (§11.4); the table is
/// capped (NZ-2), leads or follows the hunk view (TQ-6), writes levels as words (RP-9), and keeps
/// every user-supplied string out of Markdown and HTML (NFR-14).
@Suite("RP-4: the Markdown PR comment")
struct MarkdownCommentTests {
    static let goldenPath = PRReportDocumentTests.root.appending(path: "docs/conformance/ledger-pr42-m1.md")

    /// Rows that each flip with their own message, so no NZ-1 group forms.
    static func distinctRegressions(_ count: Int) -> [MatrixRow] {
        (0..<count).map { index in
            Fixture.withIssue(
                Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "t\(index)()"), .r11, "value \(index)"
            )
        }
    }

    static func summaries(_ text: String) -> [String] {
        text.components(separatedBy: "\n").compactMap { line in
            guard line.hasPrefix("<details><summary>"), line.hasSuffix("</summary>") else {
                return nil
            }
            return String(line.dropFirst("<details><summary>".count).dropLast("</summary>".count))
        }
    }

    @Test("Appendix A's comment is golden (rewrite with TD_REVIEW_WRITE_GOLDEN=1 swift test --filter MarkdownComment)")
    func golden() throws {
        let text = MarkdownComment.render(try LedgerGoldenTests.report())
        if ProcessInfo.processInfo.environment["TD_REVIEW_WRITE_GOLDEN"] == "1" {
            try Data(text.utf8).write(to: Self.goldenPath)
        }
        let committed = try String(contentsOf: Self.goldenPath, encoding: .utf8)
        #expect(committed == text, "stale: TD_REVIEW_WRITE_GOLDEN=1 swift test --filter MarkdownComment")
    }

    @Test("Appendix A: headline, the suspicious rows with FI-6's texts, the hunk view, the lower levels, provenance")
    func goldenContent() throws {
        let report = try LedgerGoldenTests.report()
        let text = MarkdownComment.render(report)
        let lines = text.components(separatedBy: "\n")
        #expect(lines.first == "### Review Evidence: `3f1c2ab` → `7a44e10`")
        #expect(lines[2] == "**3 of 215 tests change outcome between old and new code (2 suspicious · 1 expected).**\\")
        #expect(lines[3].hasPrefix("SUSPICIOUS 3 · NOTE 1 · INDETERMINATE 1 · UNINFORMATIVE 1 · EXPECTED 1 · HELD 208"))
        #expect(lines[4] == "1 test fails on the new code: `LedgerTests.FormatterTests/formatsZeroAmount()`\\")
        #expect(lines[5] == "1 test deleted or silenced: `LedgerTests.LegacyTests/testTruncatesNegative()` (deleted, "
            + "X1r Replaced; confirm intent)\\")
        #expect(lines[6].hasSuffix("· mutation: not run (test strength on changed lines unknown)\\"))
        #expect(lines[7] == "Lead: 1 discriminating test (N1) · 2 flipped (X1r, U2): per-test table first")

        let body = Inspect.bodyRows(text)
        #expect(body.map(Inspect.firstCell) == [
            "SUSPICIOUS", "SUSPICIOUS", "SUSPICIOUS", "NOTE", "INDETERMINATE", "UNINFORMATIVE", "EXPECTED",
        ])
        #expect(body.first == "| SUSPICIOUS | `LedgerTests.LegacyTests/testTruncatesNegative()` | dropped | PASS | "
            + "**FAIL@A** | **X1r Replaced; confirm intent** (replacement: `roundsNegativeHalfAwayFromZero()`)"
            + " | `Money.swift:41-58` [static] |")
        // M2 does not count in k: its finding is bold, its cells are not.
        #expect(body[2].contains("| PASS / PASS | PASS / PASS | **M2 Possibly weakened (looser)** |"))

        #expect(Self.summaries(text) == [
            "X1r · Replaced; confirm intent · <code>LedgerTests.LegacyTests/testTruncatesNegative()</code>: "
                + "why flagged / why benign",
            "U2 · Regression · <code>LedgerTests.FormatterTests/formatsZeroAmount()</code>: why flagged / why benign",
            "M2 · Possibly weakened (looser) · <code>LedgerTests.MoneyTests/totalOfEmptyIsZero()</code>: "
                + "why flagged / why benign",
            "Where to look (5 hunks)", "Note (1)", "Indeterminate (1)", "Uninformative (1)", "Expected (1)",
            "How to read this", "Provenance",
        ])
        let findings = report.rows.compactMap(\.verdict).map(\.primaryFinding).filter { $0.level == .suspicious }
        for finding in findings {
            #expect(text.contains("**Why flagged:** \(MarkdownText.ruleText(finding.whyFlagged))\\"))
            #expect(text.contains("**Why this might be benign:** \(MarkdownText.ruleText(finding.whyBenign))"))
        }
        // A rule text's quoted code stays code.
        #expect(text.contains("For a `looser (domain)` generator edit"))
        #expect(text.contains("208 held rows are not listed: `td-review pr --all` and the JSON list them"))
        #expect(text.contains("  behavior  suspicious     U2 LedgerTests.FormatterTests/formatsZeroAmount()"))
        #expect(lines.dropLast().last?.hasPrefix("<sub>base `3f1c2ab` → head `7a44e10` · td-review 0.1.0-dev") == true)
        #expect(lines.dropLast().last?.hasSuffix("full report: `td-review pr --format json`</sub>") == true)
        #expect(text.hasSuffix("</sub>\n"))
    }

    @Test("TQ-6: the table leads with the hunk view collapsed after it, or the hunk view leads, open")
    func leadOrder() throws {
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 3, 9)
        let held = (0..<3).map { Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "h\($0)()") }
        let linkage = Fixture.linkage(Dictionary(uniqueKeysWithValues: held.map { ($0.key.name, [hunk]) }))
        let heldReport = try ReportFixture.report(held, context: Fixture.context(linkage: linkage))
        let hunksFirst = MarkdownComment.render(heldReport)
        let open = try #require(hunksFirst.range(of: "**Where to look (1 hunk)**"))
        let none = try #require(hunksFirst.range(of: "Suspicious or above: none."))
        #expect(open.lowerBound < none.lowerBound)
        #expect(!Self.summaries(hunksFirst).contains { $0.hasPrefix("Where to look") })
        #expect(hunksFirst.contains("Lead: no discriminating or flipped tests: hunk view first"))
        #expect(hunksFirst.contains("3 held rows are not listed"))

        let tableFirst = MarkdownComment.render(try LedgerGoldenTests.report())
        let table = try #require(tableFirst.range(of: "| Level |"))
        let collapsed = try #require(tableFirst.range(of: "<details><summary>Where to look"))
        #expect(table.lowerBound < collapsed.lowerBound)
        #expect(!tableFirst.contains("**Where to look"))
    }

    @Test("NZ-2: 40 suspicious findings show 5 plus \"35 more\", each of the 5 with its why-flagged section")
    func cap() throws {
        let text = MarkdownComment.render(try ReportFixture.report(Self.distinctRegressions(40)))
        let body = Inspect.bodyRows(text)
        #expect(body.count == 5)
        #expect(body.allSatisfy { Inspect.firstCell($0) == "SUSPICIOUS" })
        #expect(text.contains("… 35 more suspicious-or-above: `td-review pr --all` and the JSON list them"))
        #expect(Self.summaries(text).count { $0.hasSuffix("why flagged / why benign") } == 5)
    }

    @Test("NZ-2 caps groups, not rows: 7 groups of 3 show 5 entries, then 2 more (6 rows)")
    func groupCap() throws {
        var rows: [MatrixRow] = []
        var links: [String: [HunkID]] = [:]
        for group in 0..<7 {
            for member in 0..<3 {
                let name = "g\(group)m\(member)()"
                rows.append(Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: name))
                links[name] = [Fixture.hunk("Sources/Lib/F\(group).swift", 1, 2)]
            }
        }
        let report = try ReportFixture.report(rows, context: Fixture.context(linkage: Fixture.linkage(links)))
        #expect(report.findings?.groups.count == 7)
        let text = MarkdownComment.render(report)
        let body = Inspect.bodyRows(text)
        #expect(body.count == 5)
        #expect(body.allSatisfy { $0.contains("` +2 more |") && $0.contains("**U2 ×3 Regression**") })
        #expect(text.contains("… 2 more suspicious-or-above (6 rows): `td-review pr --all` and the JSON list them"))
    }

    @Test("RP-2 and RP-3 branches: a full-run cell, the Run line, other neutral rows and passed-or-skipped")
    func branches() throws {
        let sink = MarkdownComment.render(try DocumentFixture.report())
        let selected = Inspect.bodyRows(sink).first { $0.contains("`LibTests.S/selected()`") }
        #expect(selected?.contains("| PASS (full run: FLAKY(1/3)) |") == true)
        let variants = Dictionary(uniqueKeysWithValues: FindingsDenyListTests.variants.map { ($0.name, $0) })
        let comment = { (name: String) throws -> String in
            let variant = try #require(variants[name])
            return MarkdownComment.render(try ReportFixture.report(variant.rows, context: variant.context))
        }
        #expect(try comment("test-only PR with C2 and C3").contains("\nRun: C2 Test-only change moved outcomes"))
        let neutral = try comment("other neutral collapse")
        #expect(neutral.contains("\nOTHER NEUTRAL 1 · HELD 1; whether they execute the change: unknown\\\n"))
        #expect(neutral.contains("1 held and 1 other neutral rows are not listed"))
        #expect(try comment("xctest rows").contains("HELD 1 (1 passed-or-skipped); whether they execute the change"))
    }

    @Test("RP-1, NFR-11: the terminal, the JSON and the comment all state the integrity limit")
    func integrityLimit() throws {
        for (name, report) in try DocumentFixture.all() {
            let terminal = MatrixRenderer.text(report, all: false)
            #expect(terminal.contains("  · \(MatrixRenderer.integrityLimit)\n"), "\(name)")
            let json = try #require(String(bytes: try MatrixRenderer.json(report), encoding: .utf8))
            #expect(json.contains("\"\(MatrixRenderer.integrityLimit)\""), "\(name)")
            let comment = MarkdownComment.render(report)
            #expect(comment.contains("· \(MatrixRenderer.integrityLimit)\n"), "\(name)")
            #expect(comment.contains("evidence does not hold against code attacking the harness (NFR-11)"), "\(name)")
        }
    }

    @Test("RP-1: the terminal, the JSON and the comment all state the cache hits (none: no cache is built)")
    func cacheHits() throws {
        #expect(DenyList.violations(in: MatrixRenderer.cacheLine).isEmpty)
        for (name, report) in try DocumentFixture.all() {
            let terminal = MatrixRenderer.text(report, all: false, fullProvenance: true)
            #expect(terminal.contains("  · \(MatrixRenderer.cacheLine)\n"), "\(name)")
            let json = try #require(String(bytes: try MatrixRenderer.json(report), encoding: .utf8))
            #expect(json.contains("\"\(MatrixRenderer.cacheLine)\""), "\(name)")
            let comment = MarkdownComment.render(report)
            #expect(comment.contains("· \(MatrixRenderer.cacheLine)\n"), "\(name)")
        }
    }

    @Test("NZ-2: a lower level shows 50 rows in its section, then the rest as a count")
    func lowerLevelCap() throws {
        let names = (0..<60).map { "n\($0)()" }
        let rows = names.map { Fixture.row(.new, [.r01: failA, .r11: .pass], name: $0) }
        let links = Dictionary(uniqueKeysWithValues: names.enumerated().map { index, name in
            (name, [Fixture.hunk("Sources/Lib/F\(index).swift", 1, 2)])
        })
        let report = try ReportFixture.report(rows, context: Fixture.context(linkage: Fixture.linkage(links)))
        #expect(report.findings?.groups.isEmpty == true)
        let text = MarkdownComment.render(report)
        #expect(Self.summaries(text).contains("Expected (60)"))
        #expect(Inspect.bodyRows(text).count == 50)
        #expect(text.contains("… 10 more: `td-review pr --all` and the JSON list them"))
    }

    @Test("NZ-1: a group shows once in the main table, with ×n, its short hunk and its why-flagged section")
    func group() throws {
        let hunk = Fixture.hunk("Sources/Lib/F.swift", 10, 20)
        let names = (0..<5).map { "t\($0)()" }
        let rows = names.map { Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: $0) }
        let linkage = Fixture.linkage(Dictionary(uniqueKeysWithValues: names.map { ($0, [hunk]) }))
        let text = MarkdownComment.render(try ReportFixture.report(rows, context: Fixture.context(linkage: linkage)))
        let body = Inspect.bodyRows(text)
        #expect(body.count == 1)
        #expect(body.first?.contains("| `LibTests.S/t0()` +4 more |") == true)
        #expect(body.first?.contains("| **U2 ×5 Regression** · `F.swift:10-20` |") == true)
        #expect(Self.summaries(text).first == "U2 ×5 · Regression · <code>LibTests.S/t0()</code> +4 more: "
            + "why flagged / why benign")
    }

    @Test("FI-6: the why-flagged section lists the evidence cells and their runner messages, as code")
    func evidence() throws {
        let row = Fixture.withIssue(
            Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "u()"), .r11, "Expectation failed: 1 == 2"
        )
        let text = MarkdownComment.render(try ReportFixture.report([row]))
        #expect(text.contains("Evidence: R00 PASS · R11 FAIL@A\\\n"))
        #expect(text.contains("R11: `Expectation failed: 1 == 2` at `Tests/LibTests/S.swift:3`\\\n"))
    }

    @Test("RP-9: every level cell, in every report, is its level word")
    func levelWords() throws {
        let words = Set(VerdictLevel.allCases.map(MarkdownFindingTable.levelWord))
        for (name, report) in try DocumentFixture.all() where report.findings != nil {
            let text = MarkdownComment.render(report)
            let tables = Inspect.tableLines(text).filter { $0.hasPrefix("| Level |") }
            let header = "| Level | Test | Class | old code | new code | Finding | Where to look |"
            #expect(tables.allSatisfy { $0 == header })
            for row in Inspect.bodyRows(text) {
                #expect(words.contains(Inspect.firstCell(row)), "\(name): \(row)")
            }
        }
    }

    @Test("Without the findings engine the comment is the headline, the warnings and the provenance")
    func withoutFindings() throws {
        var report = try ReportFixture.report(Self.distinctRegressions(2))
        report.findings = nil
        report.linkage = nil
        report.warnings = ["findings not evaluated: broken table"]
        let text = MarkdownComment.render(report)
        #expect(!text.contains("| Level |"))
        #expect(!text.contains("Where to look"))
        #expect(text.contains("**Warnings**\n\n```text\nfindings not evaluated: broken table\n```"))
        #expect(text.contains("<details><summary>Provenance</summary>"))
        #expect(!text.contains("every rule unmeasured"))
    }

    @Test("B1: the base-broken line leads the headline and no change of outcome is counted")
    func baseBroken() throws {
        let rows = [Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "u()")]
        let report = try ReportFixture.report(rows, context: Fixture.context(baseBroken: "R00 did not build"))
        let lines = MarkdownComment.render(report).components(separatedBy: "\n")
        #expect(lines[2] == "**Base broken (B1):** `R00 did not build`; no change of outcome is counted\\")
        #expect(!lines.contains { $0.contains("change outcome between old and new code") })
        #expect(lines.contains("Lead: base broken (B1), no change of outcome counted: hunk view first"))
    }
}
