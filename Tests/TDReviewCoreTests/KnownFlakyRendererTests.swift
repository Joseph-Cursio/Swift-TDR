import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E128: the headline's line on the tests whose finding the known-flaky list turns into a note.
@Suite("CF-2: listed tests that break are named near the top")
struct KnownFlakyRendererTests {
    private static let start = "on the known-flaky list would otherwise be suspicious or above: "

    /// A listed test that passes on the old code and fails on the new, each cell read from `runs` runs.
    private static func broken(_ name: String, runs: Int = 3, new: Outcome = failA) -> MatrixRow {
        var row = Fixture.row(.unchanged, [.r00: .pass, .r11: new], name: name)
        for index in row.cells.indices {
            row.cells[index].runs = runs
        }
        return row
    }

    private static func report(_ rows: [MatrixRow]) throws -> MatrixReport {
        var context = Fixture.context()
        context.knownFlaky = rows.map(\.key.description)
        return try ReportFixture.report(rows, context: context)
    }

    private static func line(_ rows: [MatrixRow]) throws -> String? {
        let findings = try #require(try report(rows).findings)
        return HeadlineRenderer.lines(findings, baseBroken: nil).first { $0.contains(start) }
    }

    @Test("One test that breaks in every run is named with its finding, in the terminal and in the comment")
    func oneTest() throws {
        let report = try Self.report([Self.broken("a()")])
        #expect(MatrixRenderer.text(report, all: false).contains(
            "\n1 test \(Self.start)LibTests.S/a() (U2 Regression) · passing or failing alike in all 3 runs\n"
        ))
        #expect(MarkdownComment.render(report).contains(
            "1 test \(Self.start)`LibTests.S/a()` (U2 Regression) · passing or failing alike in all 3 runs"
        ))
        #expect(report.findings?.changed == 0)
    }

    @Test("Three are named and the rest counted, and a cell that ran once claims no steadiness")
    func many() throws {
        let rows = ["a()", "b()", "c()", "d()", "e()"].map { Self.broken($0, runs: 1) }
        let line = try #require(try Self.line(rows))
        #expect(line == "5 tests \(Self.start)LibTests.S/a() (U2 Regression), LibTests.S/b() (U2 Regression), "
            + "LibTests.S/c() (U2 Regression) +2 more")
    }

    @Test("Cells that ran a different number of times give the smaller one")
    func unevenRuns() throws {
        #expect(try Self.line([Self.broken("a()", runs: 3), Self.broken("b()", runs: 2)])?
            .hasSuffix(" · passing or failing alike in each of 2 runs or more") == true)
        #expect(try Self.line([Self.broken("a()", runs: 3), Self.broken("b()", runs: 1)])?.contains("runs") == false)
    }

    @Test("No line for a listed test that is flaky here, that is fixed, or that is held")
    func noLine() throws {
        #expect(try Self.line([Self.broken("a()", new: .flaky(failures: 1, runs: 3))]) == nil)
        #expect(try Self.line([Self.broken("a()", new: .pass)]) == nil)
        #expect(try Self.line([Fixture.row(.unchanged, [.r00: failA, .r11: .pass], name: "a()")]) == nil)
    }

    @Test("A name can't break the line")
    func hostileName() throws {
        let line = try #require(try Self.line([Self.broken("`a\nNone.`()")]))
        #expect(!line.contains("\n") && line.contains("\\n"))
    }

    @Test("Cells of one test that ran a different number of times give the smaller one too")
    func unevenCells() throws {
        var row = Self.broken("a()", runs: 4)
        row.cells[row.cells.firstIndex { $0.arm == .r00 } ?? 0].runs = 2
        #expect(try Self.line([row])?.hasSuffix(" · passing or failing alike in each of 2 runs or more") == true)
        row.cells[row.cells.firstIndex { $0.arm == .r00 } ?? 0].runs = 1
        #expect(try Self.line([row])?.hasSuffix("(U2 Regression)") == true)
    }

    @Test("A finding at verify isn't in the line, and the most serious level comes first")
    func levels() throws {
        let verify = Fixture.row(
            .modifiedAssertive, [.r00: .pass, .r10: failA, .r01: failA, .r11: .pass], name: "v()"
        )
        let changed = Fixture.row(.modifiedAssertive, [.r00: .pass, .r10: failA, .r01: .pass, .r11: .pass], name: "m()")
        let removed = Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "z()")
        let report = try Self.report([verify, changed, removed, Self.broken("a()")])
        let quieted = try #require(report.findings?.knownFlaky.quieted)
        let levels = try quieted.map { test in
            let row = try #require(report.rows.first { $0.key == test.key })
            return try #require(row.verdict?.findings.filter { $0.rule != .knownFlaky }.map(\.level).min())
        }
        #expect(levels == levels.sorted() && Set(levels) == [.mostSuspicious, .suspicious], "\(quieted)")
        #expect(quieted.map(\.key.name) == ["z()", "a()", "m()"])
        // M3 is at verify: the list makes it a note, but the line doesn't name it.
        #expect(report.rows.first { $0.key.name == "v()" }?.verdict?.findings.map(\.rule).contains(.m03) == true)
        #expect(report.findings?.knownFlaky.demoted == 4)
    }

    @Test("A cell that the finding doesn't read can be flaky, and then no steadiness is claimed")
    func flakyBeside() throws {
        var row = Fixture.row(
            .modifiedAssertive, [.r00: .pass, .r10: failA, .r01: .flaky(failures: 1, runs: 3), .r11: failA],
            name: "a()"
        )
        for index in row.cells.indices {
            row.cells[index].runs = 3
        }
        #expect(try Self.line([row])
            == "1 test \(Self.start)LibTests.S/a() (M9 Modified test red at head)")
    }

    @Test("The line comes after the failing tests and before the changed test support")
    func order() throws {
        let cause = SupportCause(kind: .helper, path: "Tests/LibTests/Helpers.swift")
        let support = Fixture.row(
            .supportAffected, [.r00: .pass, .r11: .pass], name: "s()", facts: RowFacts(supportCauses: [cause])
        )
        var context = ReportFixture.testOnly()
        context.changedPaths.append(
            ChangedPath(path: cause.path, change: .modified, pathClass: .testSupport, module: "LibTests")
        )
        context.knownFlaky = ["LibTests.S/a()"]
        let report = try ReportFixture.report([Self.broken("a()"), support], context: context)
        for text in [MatrixRenderer.text(report, all: false), MarkdownComment.render(report)] {
            let starts = ["1 test fails on the new code", "1 test \(Self.start)", "Test support changed: "]
            let found = starts.compactMap { text.range(of: "\n" + $0)?.lowerBound }
            #expect(found.count == 3 && found == found.sorted())
        }
    }

    @Test("Runs count as alike when each says pass, or each says fail, and none is missing")
    func joinedRuns() {
        let cell = ArmCell(arm: .r11, cell: CellResult(outcome: failA))
        let fail = CellResult(outcome: failA)
        #expect(cell.runs == 1)
        #expect(cell.joined(with: [fail, fail], asked: 2).runs == 3)
        #expect(cell.joined(with: [fail, CellResult(outcome: .fail(site: .outside))], asked: 2).runs == 3)
        #expect(cell.joined(with: [fail], asked: 2).runs == 1)
        #expect(cell.joined(with: [fail, CellResult(outcome: .infra(raw: nil))], asked: 2).runs == 1)
        #expect(cell.joined(with: [fail, CellResult(outcome: .skipped)], asked: 2).runs == 1)
        let mixed = cell.joined(with: [fail, CellResult(outcome: .pass)], asked: 2)
        #expect(mixed.cell.outcome == .flaky(failures: 2, runs: 3) && mixed.runs == 1)
        let skipped = ArmCell(arm: .r11, cell: CellResult(outcome: .skipped))
        #expect(skipped.joined(with: [fail, fail], asked: 2) == skipped)
    }
}
