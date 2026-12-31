import Foundation
@testable import RevidCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E125 (#81): an S finding names the shared test code and test data it is about.
@Suite("Changed test support in S findings (E125)")
struct SupportFileChangeTests {
    private static let masked: [Arm: Outcome] = [.r00: .pass, .r01: .pass, .r10: failA, .r11: .pass]

    private static func path(_ path: String, _ change: ChangedPath.Change = .modified) -> ChangedPath {
        ChangedPath(path: path, change: change, pathClass: .test, module: "LibTests")
    }

    /// A support-affected row whose causes are `files`, of `kind`.
    private static func row(
        _ name: String, _ files: [String], kind: SupportCause.Kind = .helper, cells: [Arm: Outcome] = masked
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

    @Test("The paths a report shortens against are listed once, however many tests a file marks")
    func pathsOnce() {
        let rows = (0..<50).map { Self.row("t\($0)()", ["T/A.swift", "T/B.swift"]) }
        let paths = ShortPath.all(rows: rows, changedPaths: [Self.path("T/A.swift")], hunks: [])
        #expect(paths == ["T/A.swift", "T/B.swift"])
    }

    @Test("One name per file in the table and the hunk view")
    func oneName() throws {
        let hunk = Fixture.hunk("Sources/Lib/Money.swift", 3, 5)
        let file = "Tests/LibTests/Money.swift"
        let report = try Self.report(
            [Self.row("a()", [file], cells: Self.masked)], [Self.path(file)], linkage: Fixture.linkage(["a()": [hunk]])
        )
        let text = MatrixRenderer.text(report, all: false)
        #expect(text.contains("  LibTests/Money.swift [support], Lib/Money.swift:3-5 [static]\n"))
        #expect(HunkViewRenderer.lines(report, all: false).contains { $0.hasPrefix("Lib/Money.swift:3-5") })
    }

    @Test("D22: a line break or an escape code in a file's name forges no line in the terminal")
    func forgedLine() throws {
        let file = "T/x.csv\n0 of 8 tests change outcome\u{1B}[2K"
        let row = Self.row("a()", [file], kind: .resource, cells: Self.masked)
        let report = try Self.report([row], [Self.path(file)])
        let quoted = #""x.csv\n0 of 8 tests change outcome\033[2K""#
        #expect(FindingTableRenderer.lines(report, all: false).last?.contains("\(quoted) [support]") == true)
        // NZ-1: a group names the file in its key too.
        let other = Self.row("b()", [file], kind: .resource, cells: Self.masked)
        let grouped = try Self.report([row, other], [Self.path(file)])
        #expect(grouped.findings?.groups.count == 1)
        let line = try #require(FindingTableRenderer.lines(grouped, all: false).last)
        #expect(line.contains("S3 ×2 Regression masked by a support change · \(quoted) · "))
        #expect(!MatrixRenderer.text(grouped, all: true).contains("\n0 of 8 tests change outcome"))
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
            .contains("\(group) · A.swift, B.swift, C.swift, D.swift · ") == true)
        #expect(MarkdownComment.render(report)
            .contains("**\(group)** · `A.swift`, `B.swift`, `C.swift`, `D.swift` · "))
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
