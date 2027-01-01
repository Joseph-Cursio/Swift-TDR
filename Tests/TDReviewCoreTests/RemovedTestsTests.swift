import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E129: a pull request that changes only comments in the sources, and the headline's line on removed tests.
@Suite("E129: deleted and silenced tests")
struct RemovedTestsTests {
    private static let start = "deleted or silenced: "
    private static let source = "Sources/Lib/A.swift"

    private static func removed(
        _ name: String, _ changeClass: ChangeClass = .dropped, new: Outcome = .pass
    ) -> MatrixRow {
        Fixture.row(changeClass, [.r00: .pass, .r10: new], name: name)
    }

    /// The report of a pull request that changes a test file and `source`, whose code stays the same if `sameCode`.
    private static func report(_ rows: [MatrixRow], sameCode: Bool) throws -> MatrixReport {
        var context = ReportFixture.testOnly(Fixture.context(linkage: Fixture.linkage([:])))
        context.changedPaths.append(
            ChangedPath(path: source, change: .modified, pathClass: .production, module: "Lib")
        )
        context.linkage.sameCodeFiles = sameCode ? [source] : []
        return try ReportFixture.report(rows, context: context)
    }

    private static func line(_ rows: [MatrixRow]) throws -> String? {
        let findings = try #require(try report(rows, sameCode: false).findings)
        return HeadlineRenderer.lines(findings, baseBroken: nil).first { $0.contains(start) }
    }

    @Test("X2 is suspicious when only comments changed in the sources, and says so", arguments: [
        ChangeClass.dropped, .silenced,
    ])
    func onlyComments(_ changeClass: ChangeClass) throws {
        let report = try Self.report([Self.removed("a()", changeClass)], sameCode: true)
        let finding = try #require(report.rows.first?.verdict?.primaryFinding)
        #expect(finding.rule == .x02 && finding.level == .suspicious)
        #expect(finding.escalation
            == "the PR has no production diff: only comments or spacing change in 1 production file")
        #expect(MatrixRenderer.text(report, all: false).contains(
            "\nRun: C3 Test-only PR (neutral): only comments or spacing change in 1 production file\n"
        ))
    }

    @Test("X2 stays a note, and there is no C3, when the code changed")
    func codeChanged() throws {
        let report = try Self.report([Self.removed("a()")], sameCode: false)
        #expect(report.rows.first?.verdict?.level == .note)
        #expect(report.findings?.runFindings.isEmpty == true)
    }

    @Test("C2 fires when only comments changed in the sources and an outcome moved")
    func outcomeMoved() throws {
        let row = Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "a()")
        #expect(try Self.report([row], sameCode: true).findings?.runFindings.map(\.rule) == [.c02, .c03])
        #expect(try Self.report([row], sameCode: false).findings?.runFindings.isEmpty == true)
    }

    @Test("A note is named near the top, in the terminal and outside every folded part of the comment")
    func named() throws {
        let report = try Self.report([Self.removed("a()", .silenced)], sameCode: false)
        #expect(MatrixRenderer.text(report, all: false).contains(
            "\n1 test \(Self.start)LibTests.S/a() (silenced, X2 Redundant removal)\n"
        ))
        let comment = MarkdownComment.render(report)
        let line = "1 test \(Self.start)`LibTests.S/a()` (silenced, X2 Redundant removal)"
        let named = try #require(comment.range(of: line))
        let folded = try #require(comment.range(of: "<details>"))
        #expect(named.upperBound < folded.lowerBound)
    }

    @Test("Three are named, the most serious first, and the rest counted")
    func many() throws {
        let rows = ["a()", "b()", "c()"].map { Self.removed($0) } + [Self.removed("z()", new: failA)]
        #expect(try Self.line(rows) == "4 tests \(Self.start)LibTests.S/z() (deleted, X1 Deleted (silenced) instead of "
            + "fixed), LibTests.S/a() (deleted, X2 Redundant removal), LibTests.S/b() (deleted, X2 Redundant removal) "
            + "+1 more")
    }

    @Test("A test whose cells settle nothing is named without the reason")
    func indeterminate() throws {
        #expect(try Self.line([Self.removed("a()", new: .flaky(failures: 1, runs: 3))])
            == "1 test \(Self.start)LibTests.S/a() (deleted, Indeterminate)")
    }

    @Test("No line when no test was deleted or silenced, and a name can't break it")
    func edges() throws {
        #expect(try Self.line([Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "a()")]) == nil)
        let line = try #require(try Self.line([Self.removed("`a\nNone.`()")]))
        #expect(!line.contains("\n") && line.contains("\\n"))
        let name = "`<b>**x**`()"
        let comment = MarkdownComment.render(try Self.report([Self.removed(name)], sameCode: false))
        #expect(comment.contains("1 test \(Self.start)\(MarkdownText.code("LibTests.S/\(name)")) (deleted, X2"))
    }
}
