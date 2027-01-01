import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

/// E143 (#83): what was edited in a test and where, in the terminal, the comment and the JSON.
@Suite("E143: the edited tests of a report")
struct EditedTestsTests {
    private static let passes: [Arm: Outcome] = [.r00: .pass, .r01: .pass, .r10: .pass, .r11: .pass]

    private static func edited(
        reasons: [String], name: String = "t()", line: Int? = 7, changeClass: ChangeClass = .modifiedAssertive
    ) -> MatrixRow {
        var row = Fixture.row(
            changeClass, passes, name: name, facts: RowFacts(direction: .changed, reasons: reasons)
        )
        row.baseTest = TestDeclaration(key: row.key, span: LineSpan(start: 2, end: 3))
        row.headTest = TestDeclaration(key: row.key, span: line.map { LineSpan(start: $0, end: $0 + 2) })
        return row
    }

    private static func report(_ rows: [MatrixRow], links: [String: [HunkID]] = [:]) throws -> MatrixReport {
        var report = try LedgerGoldenTests.report()
        let linkage = Fixture.linkage(links)
        let outcome = try Fixture.evaluate(rows, context: Fixture.context(linkage: linkage))
        report.rows = outcome.rows
        report.findings = outcome.report
        report.linkage = linkage
        return report
    }

    @Test("The place is the head version's first line, and the reasons keep their order")
    func line() throws {
        let report = try Self.report([Self.edited(reasons: ["== → >", "expected 150 → 0"])])
        #expect(EditedTestsRenderer.lines(report, all: false) == [
            "Edited tests:", "  LibTests.S/t() (Tests/LibTests/S.swift:7): == → >; expected 150 → 0",
        ])
        let document = try #require(PRReportDocument(report).rows.first)
        #expect(document.line == 7 && document.facts.reasons == ["== → >", "expected 150 → 0"])
    }

    @Test("A test that wasn't edited has no line, and one whose place isn't known has its file")
    func others() throws {
        let new = Fixture.row(.new, [.r01: .pass, .r11: .pass])
        #expect(EditedTestsRenderer.lines(try Self.report([new]), all: true).isEmpty)
        #expect(!MarkdownComment.render(try Self.report([new])).contains("Edited tests"))
        let unknown = try Self.report([Self.edited(reasons: ["new try?"], line: nil)])
        let line = EditedTestsRenderer.lines(unknown, all: false).last
        #expect(line == "  LibTests.S/t() (Tests/LibTests/S.swift): new try?")
    }

    @Test("A restructured test, which --all lists, says so")
    func structural() throws {
        let report = try Self.report([Self.edited(reasons: [], changeClass: .modifiedStructural)])
        #expect(EditedTestsRenderer.lines(report, all: false).isEmpty)
        let line = EditedTestsRenderer.lines(report, all: true).last
        #expect(line == "  LibTests.S/t() (Tests/LibTests/S.swift:7): restructured")
    }

    @Test("A group names its first three edited tests and counts the rest; --all has each")
    func groups() throws {
        let names = ["a()", "b()", "c()", "d()", "e()"]
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 5)
        let report = try Self.report(
            names.map { Self.edited(reasons: ["expected 1 → \($0.first ?? "?")"], name: $0) },
            links: Dictionary(uniqueKeysWithValues: names.map { ($0, [hunk]) })
        )
        #expect(FindingTableRenderer.shown(report, all: false).entries.count == 1)
        let lines = EditedTestsRenderer.lines(report, all: false)
        #expect(lines.count == 5)
        #expect(lines[3] == "  LibTests.S/c() (Tests/LibTests/S.swift:7): expected 1 → c")
        #expect(lines[4] == "  … 2 more edited (--all)")
        #expect(EditedTestsRenderer.lines(report, all: true).count == 6)
        let comment = MarkdownComment.render(report)
        let third = "- `LibTests.S/c()` (`Tests/LibTests/S.swift:7`): `expected 1 → c`"
        #expect(comment.contains(third + "\n- … 2 more edited: "))
    }

    @Test("More than five reasons are counted")
    func manyReasons() throws {
        let report = try Self.report([Self.edited(reasons: (1...7).map { "reason \($0)" })])
        #expect(try #require(EditedTestsRenderer.lines(report, all: false).last).hasSuffix("; reason 5; and 2 more"))
    }

    @Test("Repository text can't break out of its line or its code span")
    func quoting() throws {
        let report = try Self.report([Self.edited(reasons: ["expected \"`@a` <b>|\" → \"\u{1B}[2J\nrow\""])])
        let lines = EditedTestsRenderer.lines(report, all: false)
        #expect(lines.count == 2 && !lines[1].contains("\u{1B}") && !lines[1].contains("\n"))
        let comment = MarkdownComment.render(report)
        #expect(comment.contains("): ``expected \"`@a` <b>|\" → \"\u{1B}[2J row\"``\n"))
    }

    /// `count` times `character`.
    private static func run(_ character: Character, _ count: Int) -> String {
        String(repeating: character, count: count)
    }

    @Test("A short reason stays, and a long one is cut")
    func cut() {
        #expect(EditedTest.shortened("== → >") == "== → >")
        #expect(EditedTest.shortened("expected 150 → 0") == "expected 150 → 0")
        let cases = "5 cases removed: \(Self.run("x", 200)) and 2 more"
        #expect(EditedTest.shortened(cases) == "5 cases removed: \(Self.run("x", 63))…\(Self.run("x", 68)) and 2 more")
        #expect(EditedTest.shortened("expected 1 → \(Self.run("b", 90))") == "expected 1 → \(Self.run("b", 79))…")
    }

    @Test("Two long values that begin alike are shown from shortly before they differ")
    func alike() {
        let lead = Self.run("a", 300)
        let reason = "expected \"\(lead)1 end\" → \"\(lead)2 end\""
        #expect(EditedTest.shortened(reason) == "expected …aaaaaaaaaa1 end\" → …aaaaaaaaaa2 end\"")
    }

    @Test("An arrow inside a value isn't the one between the values")
    func arrowInValue() {
        let lead = "\"a → \\\" b " + Self.run("k", 200)
        #expect(EditedTest.shortened("expected \(lead)1\" → \(lead)2\"") == "expected …kkkkkkkkkk1\" → …kkkkkkkkkk2\"")
        #expect(EditedTest.shortened("expected \"a → b\" → \"c\"") == "expected \"a → b\" → \"c\"")
    }
}
