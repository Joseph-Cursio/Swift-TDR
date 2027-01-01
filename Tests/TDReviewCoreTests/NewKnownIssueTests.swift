@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// E127: a known issue on the new code that the old code's run didn't show may be the pull request's own bug, so no
/// rule milder than `verify` takes it for a pass.
@Suite("Known issues not seen on the old code (E127)")
struct NewKnownIssueTests {
    private static let note = "a known issue not seen on the old code"

    /// The old version on old and new code, then the new version, whose R11 has one known issue more.
    private static func edited(_ cells: [Outcome], direction: AssertionDirection = .stricter) -> MatrixRow {
        let row = Fixture.row(
            .modifiedAssertive, [.r00: cells[0], .r10: cells[1], .r01: cells[2], .r11: cells[3]],
            facts: RowFacts(direction: direction)
        )
        return Fixture.withKnownIssues(row, old: [5], new: [5, 6])
    }

    @Test("A new test that puts the pull request's bug beside an old one is N7, not N3")
    func newTest() throws {
        let row = Fixture.row(.new, [.r01: .xfail, .r11: .xfail])
        let hidden = try Fixture.verdict(Fixture.withKnownIssues(row, old: [5], new: [5, 6]))
        #expect(hidden.primary == .n07)
        #expect(hidden.level == .suspicious)
        #expect(!hidden.has(.n03) && !hidden.has(.gate))
        for old in [[5], [5, 6]] {
            let same = Fixture.withKnownIssues(row, old: old, new: [5])
            #expect(try Fixture.verdict(same).primary == .n03)
        }
    }

    @Test("A new test whose check failed on the old code stays N6, and says that its known issue is new")
    func evidence() throws {
        let row = Fixture.row(.new, [.r01: failA, .r11: .xfail])
        for hidden in [
            Fixture.withKnownIssues(row, old: [], new: [5], notRecorded: true),
            Fixture.withKnownIssues(row, old: [5], new: [5, 6]),
            // R01 stopped before its known issue, or the issue is intermittent and didn't happen.
            Fixture.withKnownIssues(row, old: [], new: [5]),
        ] {
            let verdict = try Fixture.verdict(hidden)
            #expect(verdict.primary == .n06)
            #expect(verdict.countsInK)
            #expect(verdict.primaryFinding.annotations.contains(Self.note))
        }
        let onBoth = Fixture.withKnownIssues(row, old: [5], new: [5])
        #expect(try !Fixture.verdict(onBoth).primaryFinding.annotations.contains(Self.note))
    }

    @Test("An edit that adds the pull request's bug to a known issue gets no calm verdict", arguments: [
        ([Outcome.xfail, .xfail, .xfail, .xfail], RuleID.m2s), ([.xfail, .xfail, failA, .xfail], .m05),
        ([failA, .xfail, .xfail, .xfail], .m07),
    ])
    func calmRules(_ cells: [Outcome], _ rule: RuleID) throws {
        let verdict = try Fixture.verdict(Self.edited(cells))
        #expect(verdict.primary == .gate)
        #expect(!verdict.has(rule))
        let gate = try #require(verdict.findings.first { $0.rule == .gate })
        #expect(gate.reason?.contains("R11 XFAIL (a known issue not seen on the old code)") == true)
        // With the same known issue on both codes the rule matches.
        let same = Fixture.withKnownIssues(Self.edited(cells), old: [5], new: [5])
        #expect(try Fixture.verdict(same).primary == rule)
    }

    @Test("An old version that doesn't compile shows no known issue, so new API gives no calm verdict", arguments: [
        ([Outcome.xfail, .xfail], RuleID.m11), ([failA, .xfail], .m07),
    ])
    func newAPI(_ cells: [Outcome], _ rule: RuleID) throws {
        let verdict = try Fixture.verdict(Self.edited([cells[0], cells[1], .dncUnit, .xfail]))
        #expect(verdict.primary == .gate)
        #expect(!verdict.has(rule))
        // Without a known issue the rule matches.
        let plain = Self.edited([cells[0] == .xfail ? .pass : cells[0], .pass, .dncUnit, .pass])
        #expect(try Fixture.verdict(plain).primary == rule)
    }

    @Test("A rule at verify or above keeps its verdict, and says it", arguments: [
        ([Outcome.xfail, failA, failA, .xfail], RuleID.m03), ([.xfail, .xfail, .xfail, .xfail], .m02),
        ([.xfail, failA, .xfail, .xfail], .m04),
        ([failA, failA, .xfail, .xfail], .m06),
    ])
    func rulesThatAskForALook(_ cells: [Outcome], _ rule: RuleID) throws {
        let verdict = try Fixture.verdict(Self.edited(cells, direction: .looser))
        #expect(verdict.primary == rule)
        #expect(verdict.primaryFinding.annotations.contains(Self.note))
    }

    @Test("A helper edit that adds the pull request's bug to a known issue isn't neutral")
    func helper() throws {
        let row = Fixture.row(.supportAffected, [.r00: .xfail, .r10: .xfail, .r01: .xfail, .r11: .xfail])
        #expect(try Fixture.verdict(Fixture.withKnownIssues(row, old: [5], new: [5])).primary == .u10)
        #expect(try Fixture.verdict(Fixture.withKnownIssues(row, old: [5], new: [5, 6])).primary == .gate)
    }

    @Test("A dropped test that found the bug stays X1 beside a test that files the bug away")
    func replacement() throws {
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)
        let dropped = Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "old()")
        let context = Fixture.context(linkage: Fixture.linkage(["t()": [hunk], "old()": [hunk]]))
        let new = Fixture.row(.new, [.r01: failA, .r11: .xfail])
        let cases: [(MatrixRow, RuleID)] = [
            (Self.edited([.xfail, .xfail, failA, .xfail]), .x01),
            (Fixture.withKnownIssues(new, old: [], new: [5], notRecorded: true), .x01),
            (Fixture.withKnownIssues(new, old: [5], new: [5]), .x1r),
        ]
        for (other, expected) in cases {
            let judged = try Fixture.evaluate([other, dropped], context: context).rows
            #expect(judged.first { $0.key == dropped.key }?.verdict?.primary == expected)
        }
    }

    @Test("Nor does such a test replace the dropped one as the other half of a split")
    func splitPartner() throws {
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)
        let context = Fixture.context(linkage: Fixture.linkage(["t()": [hunk], "old()": [hunk]]))
        let split = RowFacts(links: [RowLink(kind: .possibleSplit, target: Fixture.key("t()"))])
        let dropped = Fixture.row(.dropped, [.r00: .pass, .r10: failA], name: "old()", facts: split)
        let new = Fixture.row(.new, [.r01: .xfail, .r11: .xfail])
        for (after, expected) in [([5, 6], RuleID.x01), ([5], .x1r)] {
            let partner = Fixture.withKnownIssues(new, old: [5], new: after)
            let judged = try Fixture.evaluate([partner, dropped], context: context).rows
            #expect(judged.first { $0.key == dropped.key }?.verdict?.primary == expected)
        }
    }
}
