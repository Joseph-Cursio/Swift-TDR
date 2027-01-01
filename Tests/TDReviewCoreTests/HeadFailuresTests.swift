import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E126 (#66): the headline names the tests that fail on the new code, whatever their finding.
@Suite("Tests that fail on the new code, in the headline (E126)")
struct HeadFailuresTests {
    private static func line(
        _ rows: [MatrixRow], context: FindingsContext = Fixture.context()
    ) throws -> String? {
        let findings = try Fixture.evaluate(rows, context: context).report
        return HeadlineRenderer.lines(findings, baseBroken: context.baseBroken).first { line in
            line.contains("on the new code") && !line.hasPrefix(NothingCompared.label)
        }
    }

    /// Enough passing tests that the fixture's red ones don't break the base (B1).
    private static func held(_ count: Int) -> [MatrixRow] {
        (0..<count).map { Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "held\($0)()") }
    }

    @Test("A test that only its support broke (S2, a note) is named after the level counts, in both formats")
    func brokenBySupport() throws {
        let row = Fixture.row(.supportAffected, [.r00: .pass, .r01: failA, .r10: .pass, .r11: failA], name: "sums()")
        let report = try ReportFixture.report([row], context: Fixture.context())
        #expect(report.rows.first?.verdict?.primary == .s02)
        let text = MatrixRenderer.text(report, all: false).components(separatedBy: "\n")
        #expect(text.prefix(3) == [
            "0 of 1 tests change outcome between old and new code.",
            "1 note · held: 0; whether they execute the change: unknown",
            "1 test fails on the new code: LibTests.S/sums()",
        ])
        let open = try #require(MarkdownComment.render(report).components(separatedBy: "<details>").first)
        #expect(open.contains("\n1 test fails on the new code: `LibTests.S/sums()`\\\n"))
    }

    @Test("Every kind of failure counts, in every class that has an R11 cell", arguments: [
        failA, .fail(site: .setup), .fail(site: .outside), .error, .crash, .timeout, .xpass,
    ])
    func kinds(outcome: Outcome) throws {
        for changeClass in [ChangeClass.unchanged, .supportAffected, .new, .modifiedAssertive] {
            let row = Fixture.row(changeClass, [.r00: .pass, .r01: .pass, .r10: .pass, .r11: outcome])
            #expect(try Self.line([row]) == "1 test fails on the new code: LibTests.S/t()", "\(changeClass)")
        }
    }

    @Test("What is no failure at head gives no line", arguments: [
        Outcome.pass, .skipped, .xfail, .dncUnit, .dncTarget, .notRun, .infra(raw: nil), .unattributed,
        .flaky(failures: 2, runs: 3), .unconfirmed,
    ])
    func noFailure(outcome: Outcome) throws {
        #expect(try Self.line([Fixture.row(.unchanged, [.r00: .pass, .r11: outcome])]) == nil)
    }

    @Test("A dropped test that the new code would fail isn't at head, so it isn't counted")
    func dropped() throws {
        #expect(try Self.line([Fixture.row(.dropped, [.r00: .pass, .r10: failA])]) == nil)
    }

    @Test("A test that failed at the base too is counted apart, and not named")
    func failedBefore() throws {
        let old = Fixture.row(.unchanged, [.r00: failA, .r11: failA], name: "old()")
        let new = Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "new()")
        #expect(try Self.line([old] + Self.held(8))
            == "1 test fails on the new code · 1 failed on the old code too")
        #expect(try Self.line([old, new] + Self.held(8))
            == "2 tests fail on the new code: LibTests.S/new() · 1 failed on the old code too")
    }

    @Test("The most serious come first; three are named, and the rest are counted")
    func orderAndCap() throws {
        let support: [Arm: Outcome] = [.r00: .pass, .r01: failA, .r10: .pass, .r11: failA]
        let rows = ["a()", "b()", "c()", "d()"].map { Fixture.row(.supportAffected, support, name: $0) }
            + [Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "z()")]
        #expect(try Self.line(rows)
            == "5 tests fail on the new code: LibTests.S/z(), LibTests.S/a(), LibTests.S/b() +2 more")
    }

    @Test("The full run decides, as `swift test` runs every test")
    func fullRun() throws {
        var row = Fixture.row(.supportAffected, [.r00: .pass, .r01: .pass, .r10: .pass, .r11: .pass])
        row.cells[3].fullRunCell = CellResult(outcome: failA)
        #expect(try Self.line([row]) == "1 test fails on the new code: LibTests.S/t()")
        row.cells[3] = ArmCell(arm: .r11, cell: CellResult(outcome: failA), fullRunCell: CellResult(outcome: .pass))
        #expect(try Self.line([row]) == nil)
        // The full run failed, then the selection's repeats disagreed.
        row.cells[3] = ArmCell(
            arm: .r11, cell: CellResult(outcome: .flaky(failures: 1, runs: 3)), fullRunCell: CellResult(outcome: failA)
        )
        #expect(try Self.line([row]) == nil)
    }

    @Test("A silenced test has no R11 cell, so the head's run says whether it fails", arguments: [
        (Outcome.xpass, true), (failA, true), (.xfail, false), (.skipped, false), (.pass, false),
    ])
    func silenced(outcome: Outcome, fails: Bool) throws {
        var row = Fixture.row(.silenced, [.r00: .pass, .r10: .pass], name: "off()")
        row.headKey = row.key
        var context = Fixture.context()
        let result = TestRunResult(
            key: row.key, runnerID: "off()", file: row.file, cell: CellResult(outcome: outcome)
        )
        context.arms = [ArmResult(arm: .r11, status: .ran, tests: [result])]
        let line = try Self.line([row], context: context)
        #expect(line == (fails ? "1 test fails on the new code: LibTests.S/off()" : nil))
    }

    @Test("A broken base (B1) judges nothing, and the line still says what fails")
    func brokenBase() throws {
        let context = Fixture.context(baseBroken: "the base does not build")
        let row = Fixture.row(.unchanged, [.r00: .dncTarget, .r11: failA])
        #expect(try Self.line([row], context: context) == "1 test fails on the new code: LibTests.S/t()")
    }

    @Test("NFR-14, D22, FI-9: a hostile name stays code or is quoted, and the line claims no health")
    func hostileName() throws {
        let row = Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "`<b>\u{1B}[2K`")
        let report = try ReportFixture.report([row], context: Fixture.context())
        #expect(try Self.line([row]) == #"1 test fails on the new code: "LibTests.S/`<b>\033[2K`""#)
        #expect(MarkdownComment.render(report).contains("1 test fails on the new code: `` LibTests.S/`<b>"))
        let line = try #require(try Self.line([Fixture.row(.unchanged, [.r00: .pass, .r11: failA])]))
        #expect(DenyList.violations(in: line).isEmpty)
    }
}
