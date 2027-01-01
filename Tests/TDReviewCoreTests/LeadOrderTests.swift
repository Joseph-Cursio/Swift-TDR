import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)
private let pass = Outcome.pass

/// TQ-6 (E52): the per-test table leads only when a new or modified test discriminates or a row
/// counts in FI-10's k; otherwise the hunk view leads, and the line says which condition decided.
@Suite("TQ-6: lead order follows the evidence and says why")
struct LeadOrderTests {
    static let hunk = Fixture.hunk("Sources/Lib/A.swift", 3, 9)

    static func report(_ rows: [MatrixRow], context: FindingsContext? = nil) throws -> MatrixReport {
        let linked = Dictionary(uniqueKeysWithValues: rows.map { ($0.key.name, [hunk]) })
        return try ReportFixture.report(rows, context: context ?? Fixture.context(linkage: Fixture.linkage(linked)))
    }

    static func lead(_ rows: [MatrixRow], context: FindingsContext? = nil) throws -> LeadOrder {
        try #require(try report(rows, context: context).findings?.lead)
    }

    static let hunkFirst = "lead: no discriminating or flipped tests: hunk view first"

    @Test("A test-free refactor PR (held rows only) leads with the hunk view")
    func testFreeRefactor() throws {
        let rows = (0..<3).map { Fixture.row(.unchanged, [.r00: pass, .r11: pass], name: "h\($0)()") }
        let lead = try Self.lead(rows)
        #expect(lead.view == .hunks)
        #expect(lead.line == Self.hunkFirst)
    }

    @Test("A PR whose only new tests are N3 leads with the hunk view")
    func onlyN3() throws {
        let rows = [Fixture.row(.new, [.r01: pass, .r11: pass], name: "n()")]
        let report = try Self.report(rows)
        #expect(report.rows.first?.verdict?.primary == .n03)
        #expect(report.findings?.lead.line == Self.hunkFirst)
    }

    @Test("A refactor PR whose only change row is X2 (P→P) leads with the hunk view")
    func onlyX2() throws {
        let rows = [Fixture.row(.dropped, [.r00: pass, .r10: pass], name: "x()")]
        let report = try Self.report(rows)
        #expect(report.rows.first?.verdict?.primary == .x02)
        #expect(report.findings?.lead.line == Self.hunkFirst)
    }

    @Test("A PR whose only row in k is a Support-affected S3 leads with the per-test table")
    func onlyS3() throws {
        let rows = [Fixture.row(.supportAffected, [.r00: pass, .r10: failA, .r01: pass, .r11: pass], name: "s()")]
        let report = try Self.report(rows)
        #expect(report.rows.first?.verdict?.primary == .s03)
        #expect(report.findings?.changed == 1)
        #expect(report.findings?.lead.view == .table)
        #expect(report.findings?.lead.line == "lead: 1 flipped (S3): per-test table first")
    }

    @Test("A PR whose only row in k is an M4 leads with the per-test table; M4 does not discriminate")
    func onlyM4() throws {
        let rows = [
            Fixture.row(
                .modifiedAssertive, [.r00: pass, .r10: failA, .r01: pass, .r11: pass], name: "m()",
                facts: RowFacts(direction: .looser)
            ),
        ]
        let lead = try Self.lead(rows)
        #expect(lead.discriminating == 0)
        #expect(lead.line == "lead: 1 flipped (M4): per-test table first")
    }

    @Test("Discriminating rows are not counted again as flipped; rules are listed once, in table order")
    func discriminatingAndFlipped() throws {
        let rows = [
            Fixture.row(.new, [.r01: failA, .r11: pass], name: "n1()"),
            Fixture.row(.new, [.r01: failA, .r11: pass], name: "n2()"),
            Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "u()"),
            Fixture.row(.dropped, [.r00: pass, .r10: failA], name: "x()"),
        ]
        let report = try Self.report(rows)
        let lead = try #require(report.findings?.lead)
        #expect(lead.discriminating == 2)
        #expect(lead.flipped == 2)
        #expect(report.findings?.discriminating == 2)
        let primaries = FindingTableRenderer.shown(report, all: true).entries.compactMap(\.lead.verdict?.primary)
        let tableOrder = primaries.filter { [.u02, .x01, .x1r].contains($0) }
        #expect(lead.flippedRules == tableOrder)
        #expect(lead.line == "lead: 2 discriminating tests (N1) · 2 flipped ("
            + tableOrder.map(\.rawValue).joined(separator: ", ") + "): per-test table first")
    }

    @Test("Under B1 no change of outcome is counted, so the hunk view leads and the line says why")
    func baseBroken() throws {
        let rows = [Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "u()")]
        let lead = try Self.lead(rows, context: Fixture.context(baseBroken: "R00 did not build"))
        #expect(lead.view == .hunks)
        #expect(lead.line == "lead: base broken (B1), no change of outcome counted: hunk view first")
    }

    @Test("A gated row counted in k is listed as gated, never by the internal gate ID")
    func gatedFlip() throws {
        // S3 is stopped by the unnamed R11 D and outranks U2, so E37's ceiling gates the row; the
        // R00/R10 pair still differs, so it counts in k (E41).
        let rows = [
            Fixture.row(.supportAffected, [.r00: pass, .r10: failA, .r01: pass, .r11: .dncUnit], name: "s()"),
        ]
        let report = try Self.report(rows)
        #expect(report.rows.first?.verdict?.primary == .gate)
        #expect(report.rows.first?.verdict?.countsInK == true)
        #expect(report.findings?.lead.line == "lead: 1 flipped (gated): per-test table first")
    }

    @Test("The leading section prints first, Provenance last; the lead line ends the headline, after Run")
    func sectionOrder() throws {
        let testOnly = ReportFixture.testOnly(Fixture.context(linkage: Fixture.linkage([:])))
        let held = try Self.report([Fixture.row(.unchanged, [.r00: pass, .r11: pass], name: "h()")], context: testOnly)
        let flipped = try Self.report([
            Fixture.withIssue(Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "u()"), .r11, "failed"),
        ])
        for (report, hunksFirst) in [(held, true), (flipped, false)] {
            let lines = MatrixRenderer.text(report, all: false).components(separatedBy: "\n")
            let headings = lines.filter {
                $0 == "WHERE TO LOOK" || $0.hasPrefix("Tests (") || $0 == ShortProvenance.heading
            }
            #expect(headings.count == 3)
            #expect((headings.first == "WHERE TO LOOK") == hunksFirst)
            #expect(headings.last == ShortProvenance.heading)
            let blank = try #require(lines.firstIndex(of: ""))
            #expect(lines[blank - 1].hasPrefix("lead: "))
        }
        let heldLines = MatrixRenderer.text(held, all: false).components(separatedBy: "\n")
        let run = try #require(heldLines.firstIndex { $0.hasPrefix("Run: ") })
        #expect(heldLines[run + 1].hasPrefix("lead: "))
    }

    @Test("The JSON carries the lead decision (RP-5)")
    func json() throws {
        let report = try Self.report([Fixture.row(.unchanged, [.r00: pass, .r11: failA], name: "u()")])
        let text = try #require(String(bytes: try MatrixRenderer.json(report), encoding: .utf8))
        #expect(text.contains("\"lead\""))
        #expect(text.contains("\"view\" : \"table\""))
    }
}
