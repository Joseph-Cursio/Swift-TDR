@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

/// E136: what the labels mean, and why findings were made, in the terminal's report.
@Suite("The report explains its labels and its findings")
struct ReportLegendTests {
    private static let failA = Outcome.fail(site: .assertion)

    private static let outcomes: [Outcome] = [
        .xpass, .fail(site: .assertion), .fail(site: .setup), .fail(site: .outside), .error, .crash, .timeout, .skipped,
        .xfail, .dncUnit, .dncCollateral, .dncTarget, .harnessIncompatible(reason: "target-missing"), .notRun,
        .unattributed, .cancelled, .infra(raw: nil), .flaky(failures: 1, runs: 3), .unconfirmed, .absent,
        .notMeaningful,
    ]

    @Test("Every result but PASS has a meaning, under the label the table prints", arguments: outcomes)
    func result(_ outcome: Outcome) throws {
        let item = try #require(ReportLegend.result(outcome))
        #expect(FindingTableRenderer.tableLabel(outcome).hasPrefix(item.label))
        #expect(!item.meaning.isEmpty)
    }

    @Test("PASS needs none")
    func pass() {
        #expect(ReportLegend.result(.pass) == nil)
    }

    @Test("Only the labels in use are explained, and a report without a row explains no columns")
    func onlyUsed() throws {
        let flipped = try ReportFixture.report([Fixture.row(.unchanged, [.r00: .pass, .r11: Self.failA], name: "a()")])
        let text = ReportLegend.lines(flipped, all: false).joined(separator: "\n")
        #expect(text.hasPrefix("How to read it:\n  columns: R00 = old code, old tests; "))
        #expect(text.contains("FAIL@A = "))
        #expect(text.contains("suspicious = "))
        for unused in ["DNC", "FLAKY", "most-suspicious", "expected =", "held =", "dropped"] {
            #expect(!text.contains(unused), "\(unused)")
        }
        let held = try ReportFixture.report([Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "a()")])
        #expect(ReportLegend.lines(held, all: false) == [
            "How to read it:", "  words:   discriminates = a check in the test tells the old code from the new;",
            "           held = not edited, and passes on the old code and on the new",
        ])
    }

    @Test("No line of the legend is wider than 100 characters, and none implies a bill of health")
    func width() throws {
        let lines = ReportLegend.lines(try LedgerGoldenTests.report(), all: false)
        #expect(lines.count > 10)
        #expect(lines.allSatisfy { $0.count <= ReportLegend.width })
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })
        for level in VerdictLevel.allCases {
            #expect(DenyList.violations(in: ReportLegend.meaning(level)).isEmpty)
        }
    }

    @Test("Two tests with the same rule have its reasons once; a gate's row has its own in the table")
    func reasons() throws {
        let report = try ReportFixture.report([
            Fixture.withIssue(Fixture.row(.unchanged, [.r00: .pass, .r11: Self.failA], name: "a()"), .r11, "one"),
            Fixture.withIssue(Fixture.row(.unchanged, [.r00: .pass, .r11: Self.failA], name: "b()"), .r11, "two"),
            Fixture.row(.unchanged, [.r00: .pass, .r11: .flaky(failures: 1, runs: 3)], name: "c()"),
        ])
        #expect(WhyFlaggedRenderer.lines(report, all: false) == [
            "Why flagged:", "  U2: Same spec, different result",
            "    may be harmless: An intended change whose test was not updated",
        ])
    }

    @Test("A repeated result says how many runs agree, and in which cells if not in all; the name stays the test's")
    func repeats() {
        var row = Fixture.row(.unchanged, [.r00: .pass, .r11: Self.failA], name: "a()")
        row.repeated = true
        #expect(FindingTableRenderer.repeats(row) == nil, "no run agrees, as for a flaky test")
        for index in row.cells.indices where row.cells[index].arm == .r11 {
            row.cells[index].runs = 3
        }
        #expect(FindingTableRenderer.repeats(row) == "R11: 3 runs agree")
        for index in row.cells.indices {
            row.cells[index].runs = 3
        }
        #expect(FindingTableRenderer.repeats(row) == "3 runs agree")
        #expect(FindingTableRenderer.cells(.row(row)) { $0 }[1] == row.key.description)
    }

    @Test("Links other than [static] and the word neutral are explained when the report prints them")
    func linksAndNeutral() throws {
        let report = try LedgerGoldenTests.report()
        let all = ReportLegend.lines(report, all: true).joined(separator: "\n")
        #expect(all.contains("neutral = nothing to report"))
        #expect(all.contains("[static] = "))
        #expect(!all.contains("[support]"))
    }
}
