@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E127: what compares outcomes outside the rule table reads a known issue that happens as a pass too.
@Suite("Known issues: k, repeats, contradictions, claims and the broken base (E127)")
struct KnownIssueComparisonTests {
    private static func requests(_ row: MatrixRow) -> [Arm] {
        // Enough passing tests beside it that one red cell doesn't break the base (EX-13).
        let held = (0..<9).map { Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "held\($0)()") }
        return MatrixBuilder(tier: .two, arms: []).repeatRequests([row] + held).flatMap(\.arms).sorted()
    }

    @Test("FI-10: XFAIL against a failure counts in k; against a pass, or beside one, it doesn't")
    func changesOutcome() {
        let counted = [
            Fixture.row(.unchanged, [.r00: .xfail, .r11: failA]),
            Fixture.row(.unchanged, [.r00: .crash, .r11: .xfail]),
            Fixture.row(.new, [.r01: failA, .r11: .xfail]),
            Fixture.row(.modifiedAssertive, [.r00: .xfail, .r10: failA, .r01: .xfail, .r11: .xfail]),
        ]
        let others = [
            Fixture.row(.unchanged, [.r00: .xfail, .r11: .xfail]),
            Fixture.row(.unchanged, [.r00: .xfail, .r11: .pass]),
            Fixture.row(.unchanged, [.r00: .xfail, .r11: .xpass]),
            Fixture.row(.unchanged, [.r00: .xfail, .r11: .skipped]),
            Fixture.row(.new, [.r01: .xpass, .r11: .xfail]),
            Fixture.row(.modifiedAssertive, [.r00: .xfail, .r10: failA, .r01: .pass, .r11: .pass]),
        ]
        for row in counted {
            #expect(MatrixBuilder.changesOutcome(row, tier: .two), "\(row.cells)")
        }
        for row in others {
            #expect(!MatrixBuilder.changesOutcome(row, tier: .two), "\(row.cells)")
        }
    }

    @Test("EX-5: both cells of a regression in a test with a known issue run again")
    func repeats() {
        #expect(Self.requests(Fixture.row(.unchanged, [.r00: .xfail, .r11: failA])) == [.r00, .r11])
        #expect(Self.requests(Fixture.row(.unchanged, [.r00: .xfail, .r11: .xfail])).isEmpty)
        // A hybrid cell runs again beside a failure, whether or not its own pair differs.
        let edited = Fixture.row(.modifiedAssertive, [.r00: failA, .r10: failA, .r01: .xfail, .r11: .xfail])
        #expect(Self.requests(edited) == [.r00, .r01, .r10, .r11])
    }

    @Test("E40: a randomised row that reads S4's cells through known issues says why S4 is left out")
    func randomisedSupport() throws {
        let row = Fixture.row(
            .supportAffected, [.r00: .xfail, .r10: .xfail, .r01: failA, .r11: .xfail],
            facts: RowFacts(flags: [.randomisedInputs])
        )
        #expect(try Fixture.verdict(row).annotations.contains(RowJudge.s4Excluded))
    }

    @Test("EX-5: a failure that reaches its known issue when it runs again is FLAKY, and the other way round")
    func flaky() {
        let fail = CellResult(outcome: failA)
        let known = CellResult(outcome: .xfail)
        #expect(RepetitionProtocol.combine(fail, repeats: [known, known]).outcome == .flaky(failures: 1, runs: 3))
        #expect(RepetitionProtocol.combine(known, repeats: [known, fail]).outcome == .flaky(failures: 1, runs: 3))
        #expect(RepetitionProtocol.combine(known, repeats: [known, CellResult(outcome: .pass)]) == known)
        // The runner fails a run in which the known issue doesn't happen.
        let gone = CellResult(outcome: .xpass)
        #expect(RepetitionProtocol.combine(known, repeats: [gone, gone]).outcome == .flaky(failures: 2, runs: 3))
        #expect(RepetitionProtocol.combine(gone, repeats: [known, known]).outcome == .flaky(failures: 1, runs: 3))
        #expect(RepetitionProtocol.combine(gone, repeats: [gone, gone]) == gone)
        #expect(RepetitionProtocol.combine(gone, repeats: [fail, gone]).outcome == .flaky(failures: 1, runs: 3))
    }

    @Test("CL-8: a restructured test that reaches its known issue in one version alone changed what it asserts")
    func contradiction() {
        let row = Fixture.row(.modifiedStructural, [.r00: .xfail, .r10: .xfail, .r01: failA, .r11: .xfail])
        #expect(ClassifierContradiction.apply([row]).map(\.changeClass) == [.modifiedAssertive])
        let same = Fixture.row(.modifiedStructural, [.r00: .xfail, .r10: failA, .r01: .xfail, .r11: failA])
        #expect(ClassifierContradiction.apply([same]).map(\.changeClass) == [.modifiedStructural])
    }

    @Test("EX-6: a known issue that the full run doesn't show makes the cell depend on the selection")
    func selection() throws {
        var row = Fixture.row(.new, [.r01: failA, .r11: .xfail])
        let index = try #require(row.cells.firstIndex { $0.arm == .r11 })
        row.cells[index].fullRunCell = CellResult(outcome: .skipped)
        #expect(try Fixture.verdict(row).primary == .gate)
        #expect(try !Fixture.verdict(row).countsInK)
        row.cells[index].fullRunCell = CellResult(outcome: .xfail)
        #expect(try Fixture.verdict(row).primary == .n06)
    }

    @Test("N6 claims its hunk, so a new test that passes on both codes stays a note; N7 claims nothing",
          arguments: [(failA, VerdictLevel.note), (.xpass, .suspicious)])
    func claims(_ old: Outcome, _ level: VerdictLevel) throws {
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)
        let rows = [
            Fixture.row(.new, [.r01: .pass, .r11: .pass], name: "both()"),
            Fixture.row(.new, [.r01: old, .r11: .xfail], name: "known()"),
        ]
        let context = Fixture.context(linkage: Fixture.linkage(["both()": [hunk], "known()": [hunk]]))
        let verdict = try #require(try Fixture.evaluate(rows, context: context).rows.first?.verdict)
        #expect(verdict.primary == .n03)
        #expect(verdict.level == level)
    }

    @Test("C2: a test-only pull request that breaks a test with a known issue moved an outcome")
    func testOnly() {
        #expect(RunRuleEvaluator.diagonalMoved(Fixture.row(.supportAffected, [.r00: .xfail, .r11: failA])))
        #expect(!RunRuleEvaluator.diagonalMoved(Fixture.row(.supportAffected, [.r00: .xfail, .r11: .xfail])))
    }

    @Test("EX-13: a test that reached its known issue ran and is not red")
    func brokenBase() {
        let known = (0..<4).map { Fixture.row(.unchanged, [.r00: .xfail, .r11: .xfail], name: "k\($0)()") }
        let rows = known + [Fixture.row(.unchanged, [.r00: failA, .r11: failA], name: "red()")]
        #expect(MatrixBuilder(tier: .two, arms: []).baseBroken(rows) == nil)
        #expect(MatrixBuilder(tier: .two, arms: []).baseBroken(Array(rows.dropFirst()))
            == "1 of 4 tests are red on the base (more than 20%)")
    }

    @Test("U7 says what to do where the test fails at head, and only there")
    func whatToDo() throws {
        let note = "the test fails now: remove its withKnownIssue"
        let kept = try Fixture.verdict(Fixture.row(.unchanged, [.r00: .xfail, .r11: .xpass]))
        #expect(kept.primaryFinding.annotations == [note])
        #expect(FindingTableRenderer.findingText(kept) == "U7 Known issue no longer reproduces · \(note)")
        let takenOut = try Fixture.verdict(
            Fixture.row(.modifiedAssertive, [.r00: .xfail, .r01: failA, .r10: .xpass, .r11: .pass])
        )
        #expect(takenOut.primary == .u07)
        #expect(takenOut.primaryFinding.annotations.isEmpty)
    }
}
