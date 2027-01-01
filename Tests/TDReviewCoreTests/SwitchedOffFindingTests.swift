@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

/// E141 (#87): what a passing test that is plainly switched off reads.
@Suite("E141: X2 on a test that is plainly switched off")
struct SwitchedOffFindingTests {
    private static let text = "switched off, though it passes on the new code"

    private static func row(_ name: String, off: Bool, new: Outcome = .pass) -> MatrixRow {
        var facts = RowFacts(silenceMarkers: ["disabled"])
        facts.isSwitchedOff = off
        return Fixture.row(.silenced, [.r00: .pass, .r10: new], name: name, facts: facts)
    }

    @Test("Suspicious with a code change; a condition stays a note, and a failing test stays X1")
    func levels() throws {
        let raised = try Fixture.verdict(Self.row("a()", off: true)).primaryFinding
        #expect(raised.rule == .x02 && raised.level == .suspicious && raised.escalation == Self.text)
        let note = try Fixture.verdict(Self.row("a()", off: false)).primaryFinding
        #expect(note.rule == .x02 && note.level == .note && note.escalation == nil)
        let failing = try Fixture.verdict(Self.row("a()", off: true, new: .fail(site: .assertion))).primaryFinding
        #expect(failing.rule == .x01 && failing.level == .mostSuspicious)
    }

    @Test("In a test-only pull request X2 gives that as the reason, as before")
    func testOnly() throws {
        let context = ReportFixture.testOnly(Fixture.context(linkage: Fixture.linkage([:])))
        let finding = try Fixture.verdict(Self.row("a()", off: true), context: context).primaryFinding
        #expect(finding.level == .suspicious && finding.escalation == "the PR has no production diff")
    }

    @Test("A file's tests share one line, whatever code they name")
    func oneLine() throws {
        let links = [
            "a()": [Fixture.hunk("Sources/Lib/A.swift", 1, 2)], "b()": [Fixture.hunk("Sources/Lib/B.swift", 1, 2)],
        ]
        let rows = ["a()", "b()", "c()"].map { Self.row($0, off: true) }
        let report = try ReportFixture.report(rows, context: Fixture.context(linkage: Fixture.linkage(links)))
        #expect(report.findings?.groups.map(\.count) == [3])
        #expect(MatrixRenderer.text(report, all: false).contains(
            "X2 ×3 Redundant removal (\(Self.text)) · Tests/LibTests/S.swift"
        ))
    }
}
