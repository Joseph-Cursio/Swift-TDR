@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// NZ-1's support and hunk keys, FI-10 with a gated primary, E46 links under a D2 collision, and
/// E47's C2 under a broken base.
@Suite("Findings engine: cluster keys, gated k, collision links, C2 under B1")
struct FindingsEngineReviewTests {
    @Test("NZ-1: Support-affected rows with the same support files group by them, whatever their messages")
    func supportKey() throws {
        let causes = [SupportCause(kind: .helper, path: "Tests/LibTests/Helpers.swift")]
        let rows = (0..<2).map { index in
            Fixture.withIssue(
                Fixture.row(
                    .supportAffected, [.r00: .pass, .r10: failA, .r01: .pass, .r11: .pass], name: "s\(index)()",
                    facts: RowFacts(supportCauses: causes)
                ),
                .r10, "Expectation failed: message \(index)"
            )
        }
        let outcome = try Fixture.evaluate(rows)
        #expect(outcome.rows.allSatisfy { $0.verdict?.primary == .s03 })
        let group = try #require(outcome.report.groups.first)
        #expect(outcome.report.groups.count == 1)
        #expect(group.keyKind == "support")
        #expect(group.keyText == "Tests/LibTests/Helpers.swift")
        #expect(group.count == 2)
    }

    @Test("NZ-1: U2 rows without issues that link the same hunks group by them")
    func hunkKey() throws {
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)
        let rows = ["a()", "b()"].map { Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: $0) }
        let linkage = Fixture.linkage(["a()": [hunk], "b()": [hunk]])
        let outcome = try Fixture.evaluate(rows, context: Fixture.context(linkage: linkage))
        let group = try #require(outcome.report.groups.first)
        #expect(outcome.report.groups.count == 1)
        #expect(group.rule == .u02)
        #expect(group.keyKind == "hunks")
        #expect(group.keyText == "Sources/Lib/A.swift:1-4")
        let apart = Fixture.linkage(["a()": [hunk], "b()": [Fixture.hunk("Sources/Lib/B.swift", 1, 4)]])
        #expect(try Fixture.evaluate(rows, context: Fixture.context(linkage: apart)).report.groups.isEmpty)
    }

    @Test("FI-10: a Modified old-pair flip with a FLAKY new pair counts in k at indeterminate")
    func gatedPrimaryCounts() throws {
        let row = Fixture.row(
            .modifiedAssertive, [.r00: .pass, .r10: failA, .r01: .flaky(failures: 2, runs: 3), .r11: .pass],
            name: "gated()"
        )
        let outcome = try Fixture.evaluate([row])
        let verdict = try #require(outcome.rows.first?.verdict)
        #expect(verdict.primary == .gate)
        #expect(verdict.countsInK)
        #expect(outcome.report.changed == 1)
        #expect(outcome.report.changedByLevel == [LevelCount(level: .indeterminate, count: 1)])
    }

    /// A D2 collision: a Dropped and a New row with the same key `k()`, each with a
    /// possible-split link to that key, and links recorded per class.
    static func collision(newLinks: [HunkID]) throws -> RowVerdict {
        let key = Fixture.key("k()")
        let split = RowFacts(links: [RowLink(kind: .possibleSplit, target: key)])
        let dropped = Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "k()", facts: split)
        let new = Fixture.row(.new, [.r01: .pass, .r11: .pass], name: "k()", facts: split)
        let link = { (hunk: HunkID) in HunkLink(hunk: hunk, via: .static, sides: [.base], symbols: ["f"]) }
        let linkage = LinkageReport(
            state: .built,
            rows: [
                RowHunkLinks(key: key, links: [link(Fixture.hunk("Sources/Lib/A.swift", 1, 4))], changeClass: .dropped),
                RowHunkLinks(key: key, links: newLinks.map(link), changeClass: .new),
            ],
            moduleReach: ModuleReach(reach: ["LibTests": ["Lib"]])
        )
        let outcome = try Fixture.evaluate([dropped, new], context: Fixture.context(linkage: linkage))
        return try #require(outcome.rows.first { $0.changeClass == .dropped }?.verdict)
    }

    @Test("E46: under a D2 collision a dropped P→R row is never its own split partner: X1")
    func collisionKeepsX1() throws {
        let verdict = try Self.collision(newLinks: [Fixture.hunk("Sources/Lib/B.swift", 1, 4)])
        #expect(verdict.primary == .x01)
        #expect(!verdict.has(.x1r))
    }

    @Test("E46: under a D2 collision the New row's own links make the split partner: X1r")
    func collisionSharedHunk() throws {
        let verdict = try Self.collision(newLinks: [Fixture.hunk("Sources/Lib/A.swift", 1, 4)])
        #expect(verdict.primary == .x1r)
        #expect(verdict.primaryFinding.links.split == [Fixture.key("k()")])
    }

    @Test("E47, EX-13: a test-only PR on a broken base records C3 but no C2")
    func noC2UnderB1() throws {
        let fixed = Fixture.row(.modifiedAssertive, [.r00: failA, .r10: failA, .r01: .pass, .r11: .pass])
        let broken = ReportFixture.testOnly(Fixture.context(baseBroken: "more than 20% of R00 is red"))
        #expect(try Fixture.evaluate([fixed], context: broken).report.runFindings.map(\.rule) == [.c03])
        let intact = try Fixture.evaluate([fixed], context: ReportFixture.testOnly()).report
        #expect(intact.runFindings.map(\.rule) == [.c02, .c03])
    }
}
