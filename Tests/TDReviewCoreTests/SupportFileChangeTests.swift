import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E125 (#81): the headline names the shared test code and test data that changed, and an S finding names its files.
@Suite("Changed test support in the headline and in S findings (E125)")
struct SupportFileChangeTests {
    private static let allPass: [Arm: Outcome] = [.r00: .pass, .r01: .pass, .r10: .pass, .r11: .pass]
    private static let masked: [Arm: Outcome] = [.r00: .pass, .r01: .pass, .r10: failA, .r11: .pass]

    private static func path(_ path: String, _ change: ChangedPath.Change = .modified) -> ChangedPath {
        ChangedPath(path: path, change: change, pathClass: .test, module: "LibTests")
    }

    /// A support-affected row whose causes are `files`, of `kind`.
    private static func row(
        _ name: String, _ files: [String], kind: SupportCause.Kind = .helper, cells: [Arm: Outcome] = allPass
    ) -> MatrixRow {
        let causes = files.map { SupportCause(kind: kind, path: $0) }
        return Fixture.row(.supportAffected, cells, name: name, facts: RowFacts(supportCauses: causes))
    }

    private static func report(
        _ rows: [MatrixRow], _ paths: [ChangedPath], linkage: LinkageReport = Fixture.linkage([:])
    ) throws -> MatrixReport {
        var context = Fixture.context(linkage: linkage)
        context.changedPaths = paths
        return try ReportFixture.report(rows, context: context)
    }

    /// The headline's line, `nil` when there is none.
    private static func line(_ rows: [MatrixRow], _ paths: [ChangedPath]) throws -> String? {
        let findings = try #require(try report(rows, paths).findings)
        return HeadlineRenderer.lines(findings, baseBroken: nil).first { $0.hasPrefix("Test support") }
    }

    @Test("Held tests: the line follows the level counts, in the terminal and unfolded in the comment")
    func heldTests() throws {
        let file = "Tests/LibTests/Helpers.swift"
        let report = try Self.report([Self.row("a()", [file]), Self.row("b()", [file])], [Self.path(file)])
        let text = MatrixRenderer.text(report, all: false).components(separatedBy: "\n")
        #expect(text[1] == "held: 2; whether they execute the change: unknown")
        #expect(text[2] == "Test support changed: Helpers.swift (2 tests may use it)")
        let comment = MarkdownComment.render(report)
        let open = try #require(comment.components(separatedBy: "<details>").first)
        #expect(open.contains("\nTest support changed: `Helpers.swift` (2 tests may use it)\\\n"))
    }

    @Test("Changed, added and removed files are told apart: code before data, most tests first, then by path")
    func kindsAndOrder() throws {
        let rows = [
            Self.row("a()", ["T/B.swift", "T/C.swift", "T/New.swift", "T/Old.swift"]),
            Self.row("b()", ["T/C.swift"]), Self.row("c()", ["T/A.json"], kind: .resource),
        ]
        let paths = [
            Self.path("T/A.json"), Self.path("T/B.swift"), Self.path("T/C.swift"),
            Self.path("T/New.swift", .added), Self.path("T/Old.swift", .deleted),
        ]
        #expect(try Self.line(rows, paths) == "Test support changed: C.swift (2 tests may use it), "
            + "B.swift (1 test may use it), A.json (1 test may use it) · added: New.swift (1 test may use it) · "
            + "removed: Old.swift (1 test may have used it)")
    }

    @Test("Three files are named, and the rest are counted")
    func cap() throws {
        let files = ["T/A.swift", "T/B.swift", "T/C.swift", "T/D.swift", "T/E.swift"]
        let line = try #require(try Self.line([Self.row("a()", files)], files.map { Self.path($0) }))
        #expect(line.hasSuffix("C.swift (1 test may use it) +2 more"))
        #expect(!line.contains("D.swift"))
    }

    @Test("Data files never push a helper past the cap, however many tests may use them")
    func helperBeforeData() throws {
        let data = ["T/Fixtures/a.json", "T/Fixtures/b.json", "T/Fixtures/c.json"]
        let rows = [
            Self.row("a()", data, kind: .resource), Self.row("b()", data, kind: .resource),
            Self.row("c()", ["T/Helpers.swift"]),
        ]
        let line = try #require(try Self.line(rows, (data + ["T/Helpers.swift"]).map { Self.path($0) }))
        #expect(line.hasPrefix("Test support changed: Helpers.swift (1 test may use it), a.json (2 tests may use it)"))
        #expect(line.hasSuffix(" +1 more"))
    }

    @Test("E146: a file of which only the imports changed says so, as changed even when it was renamed")
    func importsOnly() throws {
        let rows = [Self.row("a()", ["T/A.swift"], kind: .imports), Self.row("b()", ["T/B.swift"], kind: .imports)]
        let paths = [Self.path("T/A.swift"), Self.path("T/B.swift", .added)]
        #expect(try Self.line(rows, paths) == "Test support changed: imports of A.swift (1 test may use it), "
            + "imports of B.swift (1 test may use it)")
        let both = rows + [Self.row("c()", ["T/A.swift"])]
        #expect(try Self.line(both, [paths[0]]) == "Test support changed: A.swift (2 tests may use it)")
    }

    @Test("No line for what a moved test merely reaches now, though its new file changed")
    func reachedOnly() throws {
        var moved = Self.row("a()", ["T/Y.swift"])
        moved.facts.isSupportReachedByMove = true
        #expect(try Self.line([moved], [Self.path("T/X.swift"), Self.path("T/Y.swift")]) == nil)
    }

    @Test("The paths a report shortens against are listed once, however many tests a file marks")
    func pathsOnce() {
        let rows = (0..<50).map { Self.row("t\($0)()", ["T/A.swift", "T/B.swift"]) }
        let paths = ShortPath.all(rows: rows, changedPaths: [Self.path("T/A.swift")], hunks: [])
        #expect(paths == ["T/A.swift", "T/B.swift"])
    }

    @Test("One name per file in the headline, the table and the hunk view")
    func oneName() throws {
        let hunk = Fixture.hunk("Sources/Lib/Money.swift", 3, 5)
        let file = "Tests/LibTests/Money.swift"
        let report = try Self.report(
            [Self.row("a()", [file], cells: Self.masked)], [Self.path(file)], linkage: Fixture.linkage(["a()": [hunk]])
        )
        let text = MatrixRenderer.text(report, all: false)
        #expect(text.contains("\nTest support changed: LibTests/Money.swift (1 test may use it)\n"))
        #expect(text.contains("  LibTests/Money.swift [support], Lib/Money.swift:3-5 [static]\n"))
        #expect(HunkViewRenderer.lines(report, all: false).contains { $0.hasPrefix("Lib/Money.swift:3-5") })
    }

    @Test("D22: a line break or an escape code in a file's name forges no line in the terminal")
    func forgedLine() throws {
        let file = "T/x.csv\n0 of 8 tests change outcome\u{1B}[2K"
        let row = Self.row("a()", [file], kind: .resource, cells: Self.masked)
        let report = try Self.report([row], [Self.path(file)])
        let findings = try #require(report.findings)
        let quoted = #""x.csv\n0 of 8 tests change outcome\033[2K""#
        #expect(HeadlineRenderer.lines(findings, baseBroken: nil)
            .contains("Test support changed: \(quoted) (1 test may use it)"))
        #expect(FindingTableRenderer.lines(report, all: false).last?.contains("\(quoted) [support]") == true)
        // NZ-1: a group names the file in its key too.
        let other = Self.row("b()", [file], kind: .resource, cells: Self.masked)
        let grouped = try Self.report([row, other], [Self.path(file)])
        #expect(grouped.findings?.groups.count == 1)
        let line = try #require(FindingTableRenderer.lines(grouped, all: false).last)
        #expect(line.contains("S3 ×2 Regression masked by a support change · \(quoted)  "))
        #expect(!MatrixRenderer.text(grouped, all: true).contains("\n0 of 8 tests change outcome"))
    }

    @Test("Files of one name are told apart, also from changed production code")
    func names() throws {
        let file = "Tests/LibTests/Money.swift"
        let production = ChangedPath(
            path: "Sources/Lib/Money.swift", change: .modified, pathClass: .production, module: "Lib"
        )
        let line = try Self.line([Self.row("a()", [file])], [Self.path(file), production])
        #expect(line == "Test support changed: LibTests/Money.swift (1 test may use it)")
    }

    @Test("No line for a manifest, a test's own traits, or a file the pull request leaves as it is", arguments: [
        (SupportCause.Kind.manifest, "Package.swift", ["Package.swift"]),
        (.trait, "Tests/LibTests/S.swift", ["Tests/LibTests/S.swift"]),
        (.helper, "Tests/LibTests/Other.swift", ["Tests/LibTests/S.swift"]),
    ])
    func leftOut(kind: SupportCause.Kind, file: String, changed: [String]) throws {
        #expect(try Self.line([Self.row("a()", [file], kind: kind)], changed.map { Self.path($0) }) == nil)
    }

    @Test("A test that is not at both revisions is not counted")
    func goneTest() throws {
        let gone = Fixture.row(
            .silenced, [.r00: .pass, .r10: .pass], name: "gone()",
            facts: RowFacts(supportCauses: [SupportCause(kind: .helper, path: "T/A.swift")], silenceMarkers: ["m"])
        )
        #expect(try Self.line([gone], [Self.path("T/A.swift")]) == nil)
        #expect(try Self.line([gone, Self.row("a()", ["T/A.swift"])], [Self.path("T/A.swift")])
            == "Test support changed: A.swift (1 test may use it)")
    }

    @Test("NFR-14, FI-9: a hostile file name stays in a code span, and the line claims no health")
    func hostileName() throws {
        let file = "T/`<b>**x**.swift"
        let report = try Self.report([Self.row("a()", [file])], [Self.path(file)])
        #expect(MarkdownComment.render(report).contains("Test support changed: `` `<b>**x**.swift `` (1 test"))
        let line = try #require(try Self.line([Self.row("a()", ["T/A.swift"])], [Self.path("T/A.swift")]))
        #expect(DenyList.violations(in: line).isEmpty)
    }

    @Test("S3 names the support file before the hunk, in the terminal and in the comment")
    func maskedRegression() throws {
        let hunk = Fixture.hunk("Sources/Lib/L.swift", 3, 5)
        let file = "Tests/LibTests/Helpers.swift"
        let report = try Self.report(
            [Self.row("a()", [file], cells: Self.masked)], [Self.path(file)], linkage: Fixture.linkage(["a()": [hunk]])
        )
        #expect(report.rows.first?.verdict?.primary == .s03)
        #expect(FindingTableRenderer.lines(report, all: false).last?
            .hasSuffix("  Helpers.swift [support], L.swift:3-5 [static]") == true)
        #expect(MarkdownComment.render(report).contains("| `Helpers.swift` [support], `L.swift:3-5` [static] |"))
    }

    @Test("A grouped S3 names its files up to the cap, and counts the rest")
    func maskedGroup() throws {
        let files = ["T/A.swift", "T/B.swift", "T/C.swift", "T/D.swift"]
        let rows = ["a()", "b()"].map { Self.row($0, files, cells: Self.masked) }
        let report = try Self.report(rows, files.map { Self.path($0) })
        #expect(report.findings?.groups.count == 1)
        let group = "S3 ×2 Regression masked by a support change"
        #expect(FindingTableRenderer.lines(report, all: false).last?
            .contains("\(group) · A.swift, B.swift, C.swift, D.swift  ") == true)
        #expect(MarkdownComment.render(report)
            .contains("**\(group)** · `A.swift`, `B.swift`, `C.swift`, `D.swift` | "))
        #expect(FindingTableRenderer.lines(report, all: false).last?.hasSuffix(
            "  A.swift [support], B.swift [support], C.swift [support], no changed symbol referenced +1 more"
        ) == true)
    }

    @Test("A finding that is not about the support change keeps its one place and the count")
    func otherFinding() throws {
        let hunk = Fixture.hunk("Sources/Lib/L.swift", 3, 5)
        let cells: [Arm: Outcome] = [.r00: .pass, .r01: .pass, .r10: failA, .r11: failA]
        let row = Self.row("a()", ["T/A.swift"], cells: cells)
        let report = try Self.report([row], [Self.path("T/A.swift")], linkage: Fixture.linkage(["a()": [hunk]]))
        #expect(report.rows.first?.verdict?.primary == .u02)
        #expect(FindingTableRenderer.lines(report, all: false).last?
            .hasSuffix("  L.swift:3-5 [static] +1 more") == true)
    }
}
