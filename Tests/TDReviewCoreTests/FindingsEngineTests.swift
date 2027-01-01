@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// CL-8, FI-10, E41, E46, NZ-1, NFR-1: the engine across rows.
@Suite("Findings engine")
struct FindingsEngineTests {
    @Test("CL-8: a structural edit that changes R10 vs R11 is reclassified and flagged")
    func classifierContradiction() throws {
        let row = Fixture.row(.modifiedStructural, [.r00: .pass, .r10: .pass, .r01: .pass, .r11: failA])
        let outcome = try Fixture.evaluate([row])
        let judged = try #require(outcome.rows.first)
        #expect(judged.changeClass == .modifiedAssertive)
        #expect(judged.facts.flags.contains(.classifierContradiction))
        #expect(judged.facts.direction == .unknown)
    }

    @Test("CL-8: a FLAKY R10 never triggers it")
    func classifierContradictionFlaky() throws {
        let row = Fixture.row(
            .modifiedStructural, [.r00: .pass, .r10: .flaky(failures: 2, runs: 3), .r01: .pass, .r11: .pass]
        )
        #expect(try Fixture.evaluate([row]).rows.first?.changeClass == .modifiedStructural)
    }

    @Test("FI-10: an M4 counts once at suspicious, X1 at most-suspicious; U5, S4, N2 and a FLAKY dropped row do not")
    func changeOutcome() throws {
        let rows = [
            Fixture.row(.modifiedAssertive, [.r00: .pass, .r10: failA, .r01: .pass, .r11: .pass], name: "m4()"),
            Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "x1()"),
            Fixture.row(.unchanged, [.r00: failA, .r11: .error], name: "u5()"),
            Fixture.row(.supportAffected, [.r00: .pass, .r10: .pass, .r01: failA, .r11: .pass], name: "s4()"),
            Fixture.row(.new, [.r01: .dncUnit, .r11: .pass], name: "n2()"),
            Fixture.row(.dropped, [.r00: .pass, .r10: .flaky(failures: 1, runs: 3)], name: "flaky()"),
        ]
        let report = try Fixture.evaluate(rows).report
        #expect(report.changed == 2)
        #expect(report.changedByLevel == [
            LevelCount(level: .mostSuspicious, count: 1), LevelCount(level: .suspicious, count: 1),
        ])
    }

    @Test("E41: a differing pair whose cell is selection-dependent is not counted")
    func selectionDependent() throws {
        var row = Fixture.row(.unchanged, [.r00: .pass, .r11: failA])
        row.cells[0].fullRunCell = CellResult(outcome: failA)
        row.cells[0].run = .selection
        let verdict = try Fixture.verdict(row)
        #expect(!verdict.countsInK)
        #expect(verdict.primary == .gate)
    }

    @Test("E46: N3 is raised when it links a hunk no discriminating row links, not when one does")
    func n3Raise() throws {
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)
        let n3Row = Fixture.row(.new, [.r01: .pass, .r11: .pass], name: "n3()")
        let n1Row = Fixture.row(.new, [.r01: failA, .r11: .pass], name: "n1()")
        let alone = try Fixture.evaluate([n3Row], context: Fixture.context(linkage: Fixture.linkage(["n3()": [hunk]])))
        #expect(alone.rows.first?.verdict?.level == .suspicious)
        let bothLinked = Fixture.linkage(["n3()": [hunk], "n1()": [hunk]])
        let claimed = try Fixture.evaluate([n3Row, n1Row], context: Fixture.context(linkage: bothLinked))
        #expect(claimed.rows.first { $0.key.name == "n3()" }?.verdict?.level == .note)
    }

    @Test("E46: X1r through a possible-split partner needs a shared hunk")
    func splitPartner() throws {
        let partner = Fixture.key("partner()")
        let dropped = Fixture.row(
            .dropped, [.r00: .pass, .r10: failA], name: "old()",
            facts: RowFacts(links: [RowLink(kind: .possibleSplit, target: partner)])
        )
        let other = Fixture.row(.new, [.r01: .pass, .r11: .pass], name: "partner()")
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)
        let sharedLinkage = Fixture.linkage(["old()": [hunk], "partner()": [hunk]])
        let shared = try Fixture.evaluate([dropped, other], context: Fixture.context(linkage: sharedLinkage))
        #expect(shared.rows.first { $0.key.name == "old()" }?.verdict?.primary == .x1r)
        let apart = try Fixture.evaluate([dropped, other], context: Fixture.context(linkage: Fixture.linkage([
            "old()": [hunk], "partner()": [Fixture.hunk("Sources/Lib/B.swift", 1, 2)],
        ])))
        #expect(apart.rows.first { $0.key.name == "old()" }?.verdict?.primary == .x01)
    }

    @Test("NZ-1: one API break across 300 tests is one U8 group of 300")
    func clustering() throws {
        let issue = IssueEvidence(
            location: IssueLocation(path: "Tests/LibTests/S.swift", line: 3), message: "cannot find 'f' in scope"
        )
        let rows = (0..<300).map { index in
            var row = Fixture.row(.unchanged, [.r00: .pass, .r11: .dncUnit], name: "t\(index)()")
            row.cells[3].cell = CellResult(outcome: .dncUnit, issues: [issue])
            return row
        }
        let outcome = try Fixture.evaluate(rows)
        #expect(outcome.report.groups.count == 1)
        #expect(outcome.report.groups.first?.count == 300)
        #expect(outcome.report.groups.first?.rule == .u08)
        #expect(outcome.rows.allSatisfy { $0.verdict?.group == outcome.report.groups.first?.id })
    }

    @Test("NZ-1, E115: one cause whose message names a private type's address, another in each process, is one group")
    func privateTypeAddresses() throws {
        let rows = ["1083b1784", "f9c2be1af2ec"].enumerated().map { index, address in
            var row = Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "t\(index)")
            let message = "XCTAssertNil failed: \"LibTests.(unknown context at $\(address)).Probe()\""
            row.cells[3].cell = CellResult(outcome: failA, issues: [IssueEvidence(location: nil, message: message)])
            return row
        }
        #expect(try Fixture.evaluate(rows).report.groups.map(\.count) == [2])
    }

    @Test("NFR-1: shuffled rows give the same verdicts and report")
    func determinism() throws {
        let rows = [
            Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "a()"),
            Fixture.row(.new, [.r01: failA, .r11: .pass], name: "b()"),
            Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "c()"),
        ]
        let forward = try Fixture.evaluate(rows)
        let backward = try Fixture.evaluate(rows.reversed())
        #expect(forward.report == backward.report)
        #expect(forward.rows.sorted { $0.key < $1.key } == backward.rows.sorted { $0.key < $1.key })
    }
}
