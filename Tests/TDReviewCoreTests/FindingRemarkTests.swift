import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E140 (#87): X1's second title, and the tests a finding names.
@Suite("E140: a new test beside a deleted one, and remarks")
struct FindingRemarkTests {
    private static let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 5)
    private static let otherHunk = Fixture.hunk("Sources/Lib/B.swift", 1, 5)
    private static let plain = "Deleted (silenced) instead of fixed"
    private static let second = "Old check now fails; a new test of the same code doesn't show the change"

    private static func old(_ changeClass: ChangeClass = .dropped, name: String = "old()") -> MatrixRow {
        Fixture.row(changeClass, [.r00: .pass, .r10: failA], name: name)
    }

    private static func added(_ name: String = "new()", old: Outcome = .pass, new: Outcome = .pass) -> MatrixRow {
        Fixture.row(.new, [.r01: old, .r11: new], name: name)
    }

    private static func finding(_ rows: [MatrixRow], links: [String: [HunkID]]) throws -> Finding {
        let outcome = try Fixture.evaluate(rows, context: Fixture.context(linkage: Fixture.linkage(links)))
        return try #require(outcome.rows.first?.verdict?.primaryFinding)
    }

    @Test("The second title, at the same level, names the new test")
    func secondTitle() throws {
        let finding = try Self.finding(
            [Self.old(), Self.added(), Self.added("newer()")],
            links: ["old()": [Self.hunk], "new()": [Self.hunk], "newer()": [Self.hunk]]
        )
        #expect(finding.rule == .x01 && finding.level == .mostSuspicious && finding.title == Self.second)
        #expect(finding.remarks.map(\.text) == ["passes on the old code too: LibTests.S/new() and 1 more"])
    }

    @Test("The first title stays when the new test names other code, settles nothing, or the old one is silenced")
    func firstTitle() throws {
        let shared = ["old()": [Self.hunk], "new()": [Self.hunk]]
        let cases: [(rows: [MatrixRow], links: [String: [HunkID]])] = [
            ([Self.old(), Self.added()], ["old()": [Self.hunk], "new()": [Self.otherHunk]]),
            ([Self.old(), Self.added(old: .flaky(failures: 1, runs: 3))], shared),
            ([Self.old(), Self.added(new: failA)], shared),
            ([Self.old(.silenced), Self.added()], shared),
        ]
        for (index, sample) in cases.enumerated() {
            let finding = try Self.finding(sample.rows, links: sample.links)
            #expect(finding.title == Self.plain && finding.remarks.isEmpty, "case \(index)")
        }
    }

    @Test("Rows with different titles don't share a group, though they fail with one message")
    func groups() throws {
        let rows = ["a()", "b()", "c()", "d()"].map { Fixture.withIssue(Self.old(name: $0), .r10, "same") }
        let links = [
            "a()": [Self.hunk], "b()": [Self.hunk], "new()": [Self.hunk],
            "c()": [Self.otherHunk], "d()": [Self.otherHunk],
        ]
        let report = try ReportFixture.report(
            rows + [Self.added()], context: Fixture.context(linkage: Fixture.linkage(links))
        )
        let groups = (report.findings?.groups ?? []).filter { $0.rule == .x01 }
        #expect(groups.map { $0.members.map(\.key.name) }.sorted { $0[0] < $1[0] } == [["a()", "b()"], ["c()", "d()"]])
        let text = MatrixRenderer.text(report, all: false)
        #expect(text.contains("X1 ×2 \(Self.second)") && text.contains("X1 ×2 \(Self.plain)"))
        #expect(text.components(separatedBy: "passes on the old code too: LibTests.S/new()").count == 2)
    }

    private static func removed(_ name: String, replacedBy names: [String], new: Outcome = .pass) -> MatrixRow {
        var facts = RowFacts()
        facts.possibleReplacements = names.map { Fixture.key($0) }
        return Fixture.row(.dropped, [.r00: .pass, .r10: new], name: name, facts: facts)
    }

    @Test("E142: X2 and N3 name each other at their levels, when both tests pass on the new code")
    func replacement() throws {
        let rows = [
            Self.removed("a()", replacedBy: ["new()"]), Self.removed("b()", replacedBy: ["new()"]),
            Self.removed("c()", replacedBy: ["new()"], new: failA), Self.removed("d()", replacedBy: ["broken()"]),
            Self.added(), Self.added("broken()", new: failA),
        ]
        let linkage = Fixture.linkage(["new()": [Self.hunk]])
        let outcome = try Fixture.evaluate(rows, context: Fixture.context(linkage: linkage))
        let findings = try outcome.rows.map { try #require($0.verdict?.primaryFinding) }
        #expect(findings.map { $0.remarks.map(\.text) } == [
            ["may be replaced by LibTests.S/new()"], ["may be replaced by LibTests.S/new()"], [], [],
            ["may replace LibTests.S/a() and 1 more"], [],
        ])
        #expect(findings[0].rule == .x02 && findings[0].level == .note)
        #expect(findings[4].rule == .n03 && findings[4].level == .suspicious)
    }

    @Test("E142: X2 names the test that may run its body now")
    func step() throws {
        var facts = RowFacts(silenceMarkers: ["no-longer-discoverable"])
        facts.callersOfItsBody = [Fixture.key("testFlow"), Fixture.key("testSkipped")]
        let rows = [
            Fixture.row(.silenced, [.r00: .pass, .r10: .pass], name: "testTotal", facts: facts),
            Self.added("testFlow"), Self.added("testSkipped", new: .skipped),
        ]
        let finding = try #require(try Fixture.evaluate(rows).rows.first?.verdict?.primaryFinding)
        #expect(finding.rule == .x02 && finding.remarks.map(\.text) == ["its body may now run in LibTests.S/testFlow"])
    }

    @Test("NFR-14: a name in a remark is code in the comment and can't break a line in the terminal")
    func hostileName() throws {
        let name = "`ping @octocat\n<b>`()"
        let rows = [Self.old(), Self.added(name)]
        let report = try ReportFixture.report(
            rows, context: Fixture.context(linkage: Fixture.linkage(["old()": [Self.hunk], name: [Self.hunk]]))
        )
        let line = try #require(MarkdownComment.render(report).split(separator: "\n").first {
            $0.contains("passes on the old code too")
        })
        #expect(!MarkdownInspection.withoutCode(String(line)).contains("octocat"))
        #expect(MatrixRenderer.text(report, all: false).contains("too: \"LibTests.S/`ping @octocat\\n<b>`()\""))
    }
}
