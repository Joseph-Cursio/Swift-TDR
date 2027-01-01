import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// RP-3, NZ-1, NZ-2 (E48): what the table shows decides what the Evidence block shows, and a
/// group's FINDING reads like a row's.
@Suite("Finding table: groups, the cap and the evidence that follows them")
struct FindingTableRendererTests {
    /// The Evidence block's lines of `text`, empty when it has none.
    static func evidence(_ text: String) -> [String] {
        guard let start = text.range(of: "\nEvidence:\n") else {
            return []
        }
        let rest = text[start.upperBound...]
        let block = rest.components(separatedBy: "\n\nHow to read it:")[0]
        return block.split(separator: "\n").map(String.init)
    }

    @Test("Evidence follows the table: 300 grouped U8 rows show the group lead's evidence only")
    func groupEvidence() throws {
        let rows = (0..<300).map { index in
            Fixture.withIssue(
                Fixture.row(.unchanged, [.r00: .pass, .r11: .dncUnit], name: "t\(index)()"), .r11,
                "cannot find 'f' in scope"
            )
        }
        let report = try ReportFixture.report(rows)
        #expect(report.findings?.groups.count == 1)
        let lead = try #require(FindingTableRenderer.shown(report, all: false).entries.first?.lead)
        let shown = Self.evidence(MatrixRenderer.text(report, all: false))
        #expect(shown.count == 1)
        #expect(shown.first?.hasPrefix("  \(lead.key.description) R11 ") == true)
        #expect(Self.evidence(MatrixRenderer.text(report, all: true)).count == 300)
    }

    @Test("Evidence follows the NZ-2 cap: 120 rows give evidence for the 50 shown only")
    func cappedEvidence() throws {
        let rows = (0..<120).map { index in
            Fixture.withIssue(
                Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "t\(index)()"), .r11,
                "Expectation failed: value \(index)"
            )
        }
        let report = try ReportFixture.report(rows)
        #expect(report.findings?.groups.isEmpty == true)
        let (entries, hidden) = FindingTableRenderer.shown(report, all: false)
        #expect(entries.count == 50)
        #expect(hidden == 70)
        let shown = Self.evidence(MatrixRenderer.text(report, all: false))
        #expect(shown.count == 50)
        let shownKeys = Set(entries.map(\.lead.key.description))
        for line in shown {
            let key = String(line.dropFirst(2).prefix { $0 != " " })
            #expect(shownKeys.contains(key), "\(line)")
        }
        #expect(Self.evidence(MatrixRenderer.text(report, all: true)).count == 120)
    }

    @Test("NZ-1: a hunks-key U2 group reads its title, and the short hunk; the badge that all such rows have is not")
    func hunkGroupText() throws {
        let hunk = Fixture.hunk("Sources/Lib/F.swift", 10, 20)
        let names = (0..<5).map { "t\($0)()" }
        let rows = names.map { Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: $0) }
        let linkage = Fixture.linkage(Dictionary(uniqueKeysWithValues: names.map { ($0, [hunk]) }))
        let report = try ReportFixture.report(rows, context: Fixture.context(linkage: linkage))
        #expect(report.findings?.groups.map(\.keyKind) == ["hunks"])
        let lines = FindingTableRenderer.lines(report, all: false)
        #expect(lines.count == 2)
        let line = try #require(lines.last)
        #expect(line.contains("LibTests.S/t0() +4 more"))
        #expect(line.contains("U2 ×5 Regression · F.swift:10-20  "))
        #expect(!line.contains(RowVerdict.unconfirmed))
        #expect(!line.contains("Sources/Lib/F.swift"))
    }

    @Test("NZ-1: a gate group reads ×n and its reason, never the word gate")
    func gateGroupText() throws {
        let rows = (0..<12).map { Fixture.row(.new, [.r11: .pass], name: "n\($0)()") }
        let report = try ReportFixture.report(rows, context: Fixture.context(tier: .zero))
        #expect(report.findings?.groups.map(\.rule) == [.gate])
        let lines = FindingTableRenderer.lines(report, all: false)
        let line = try #require(lines.last)
        #expect(line.contains("LibTests.S/n0() +11 more"))
        #expect(line.contains("×12 R01 not run (tier 0)"))
        #expect(!line.lowercased().contains("gate"))
    }
}
