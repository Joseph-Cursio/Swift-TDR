@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture
private typealias Head = HeadFailureFixture

/// E100: a head whose own build failed (R11 build-failed) counts no change of outcome, its rows name
/// the failed build before a harness limit, and the lead says why the hunk view leads.
@Suite("E100: a head whose build failed, in the findings engine")
struct HeadBuildFailureFindingsTests {
    @Test("custom-dump #166's shape: the gate naming R11 outranks H1, one reason group, no k, the lead says why")
    func customDumpShape() throws {
        let rows = (0..<3).map { Head.driftRow("s\($0)()") }
        let outcome = try Fixture.evaluate(rows, context: Head.context(Head.driftArms()))
        for row in outcome.rows {
            let verdict = try #require(row.verdict)
            #expect(verdict.primary == .gate)
            #expect(verdict.primaryFinding.reason == "R11 DNC(target)")
            #expect(verdict.findings.contains { $0.rule == .h01 })
            #expect(!verdict.countsInK)
        }
        let report = outcome.report
        #expect(report.groups.count == 1)
        #expect(report.groups.first?.keyKind == "reason")
        #expect(report.groups.first?.keyText == "R11 DNC(target)")
        #expect(report.groups.first?.count == 3)
        #expect(report.changed == nil)
        #expect(report.headBroken?.arms == [.r11])
        #expect(report.headBroken?.detail == Head.detail)
        #expect(report.headBroken?.diagnostic == Head.diagnostic)
        #expect(report.lead.headBroken)
        #expect(!report.lead.baseBroken)
        #expect(report.lead.view == .hunks)
        #expect(report.lead.line == "lead: head build failed, no change of outcome counted: hunk view first")
    }

    @Test("No drift: R10 blocked by R11 is named with it, and the rows' gate reasons list their cells in arm order")
    func blockedR10() throws {
        let rows = [
            Fixture.row(.unchanged, [.r00: .pass, .r11: .dncTarget], name: "u()"),
            Fixture.row(.supportAffected, [.r00: .pass, .r01: .pass, .r10: .dncTarget, .r11: .dncTarget], name: "s()"),
            Fixture.row(.dropped, [.r00: .pass, .r10: .dncTarget], name: "d()"),
            Fixture.row(.new, [.r01: .pass, .r11: .dncTarget], name: "n()"),
        ]
        let context = Head.context(Head.blockedArms())
        let failure = try #require(context.headBroken)
        #expect(failure.arms == [.r10, .r11])
        #expect(failure.line == "Head build failed (R10, R11 build-failed): Package.swift does not build; "
            + "no change of outcome is counted")
        let outcome = try Fixture.evaluate(rows, context: context)
        #expect(Self.reasons(outcome) == [
            "d()": "R10 DNC(target)",
            "n()": "R11 DNC(target)",
            "s()": "R10 DNC(target) · R11 DNC(target)",
            "u()": "R11 DNC(target)",
        ])
        #expect(outcome.rows.allSatisfy { $0.verdict?.primary == .gate && $0.verdict?.countsInK == false })
        // NZ-1 groups two or more rows: u() and n() share their reason (E48).
        #expect(outcome.report.groups.map(\.keyText) == ["R11 DNC(target)"])
        #expect(outcome.report.groups.first?.count == 2)
        #expect(outcome.report.changed == nil)
    }

    @Test("Tiers 0 and 1: the gate reason still lists every blocking cell in arm order (§6.7, E37)")
    func lowerTiers() throws {
        let tierZero = try Fixture.evaluate(
            [
                Fixture.row(.unchanged, [.r00: .pass, .r11: .dncTarget], name: "u()"),
                Fixture.row(.supportAffected, [.r00: .pass, .r11: .dncTarget], name: "s()"),
                Fixture.row(.new, [.r11: .dncTarget], name: "n()"),
            ],
            context: Head.context(Head.tieredArms(.zero), tier: .zero)
        )
        #expect(Self.reasons(tierZero) == [
            "n()": "R01 not run (tier 0) · R11 DNC(target)",
            "s()": "R01 not run (tier 0) · R10 not run (tier 0) · R11 DNC(target)",
            "u()": "R11 DNC(target)",
        ])
        #expect(tierZero.rows.allSatisfy { $0.verdict?.primary == .gate })
        #expect(tierZero.report.headBroken?.arms == [.r11])
        #expect(tierZero.report.changed == nil)
        let tierOne = try Fixture.evaluate(
            [
                Fixture.row(.unchanged, [.r00: .pass, .r11: .dncTarget], name: "u()"),
                Fixture.row(.supportAffected, [.r00: .pass, .r01: .pass, .r11: .dncTarget], name: "s()"),
                Fixture.row(.new, [.r01: .pass, .r11: .dncTarget], name: "n()"),
            ],
            context: Head.context(Head.tieredArms(.one), tier: .one)
        )
        #expect(Self.reasons(tierOne) == [
            "n()": "R11 DNC(target)",
            "s()": "R10 not run (tier 1) · R11 DNC(target)",
            "u()": "R11 DNC(target)",
        ])
        #expect(tierOne.report.groups.map(\.keyText) == ["R11 DNC(target)"])
        #expect(tierOne.report.lead.line == "lead: head build failed, no change of outcome counted: hunk view first")
    }

    @Test("Control: R11 ran with a target given up beside R01 HARNESS-INCOMPATIBLE keeps E37's order and k")
    func controlRepairFailedTarget() throws {
        let arms = [
            ArmResult(arm: .r00, status: .ran),
            ArmResult(arm: .r01, status: .harnessIncompatible, statusDetail: Head.drift),
            ArmResult(arm: .r10, status: .ran),
            ArmResult(
                arm: .r11, status: .ran,
                repair: RepairReport(
                    rounds: [], failedTargets: [TargetFailure(target: "LibTests", reason: "no location")]
                )
            ),
        ]
        let row = Fixture.row(
            .supportAffected,
            [.r00: .pass, .r01: .harnessIncompatible(reason: Head.drift), .r10: .pass, .r11: .dncTarget]
        )
        let context = Head.context(arms)
        #expect(context.headBroken == nil)
        let outcome = try Fixture.evaluate([row], context: context)
        #expect(outcome.rows.first?.verdict?.primary == .h01)
        #expect(outcome.report.changed == 0)
        #expect(outcome.report.headBroken == nil)
        #expect(!outcome.report.lead.headBroken)
    }

    @Test("Control: R10 build-failed while R11 ran is no head failure, and E37's order holds")
    func controlR10Alone() throws {
        let arms = [
            ArmResult(arm: .r00, status: .ran),
            ArmResult(arm: .r01, status: .harnessIncompatible, statusDetail: Head.drift),
            ArmResult(arm: .r10, status: .buildFailed, statusDetail: "repair exhausted"),
            ArmResult(arm: .r11, status: .ran),
        ]
        let row = Fixture.row(
            .supportAffected,
            [.r00: .pass, .r01: .harnessIncompatible(reason: Head.drift), .r10: .dncTarget, .r11: .pass]
        )
        let context = Head.context(arms)
        #expect(context.headBroken == nil)
        let verdict = try Fixture.verdict(row, context: context)
        #expect(verdict.primary == .h01)
        #expect(verdict.findings.contains { $0.rule == .gate && $0.reason == "R10 DNC(target)" })
    }

    @Test("E41: no row counts in k under a failed head build, even one whose pair differs")
    func noRowCounts() throws {
        // A profile that ran R10 beside a failed R11 would still count nothing.
        let row = Fixture.row(.dropped, [.r00: .pass, .r10: .fail(site: .assertion)])
        #expect(row.changesOutcome)
        let outcome = try Fixture.evaluate([row], context: Head.context(Head.driftArms()))
        #expect(outcome.rows.first?.verdict?.countsInK == false)
        #expect(outcome.report.changed == nil)
        #expect(outcome.report.changedByLevel.isEmpty)
    }

    @Test("SW-9: under package-level drift a dropped row of a target that still exists is no deleted target")
    func driftIsNoDeletedTarget() throws {
        let kept = Fixture.row(.dropped, [.r00: .pass, .r10: .harnessIncompatible(reason: Head.drift)], name: "d()")
        var context = Head.context(Head.driftArms())
        context.headTestModules = [kept.key.module]
        let report = try Fixture.evaluate([Head.driftRow("s()"), kept], context: context).report
        #expect(report.removedTargetRows == 0)
        #expect(!FindingsProvenance.lines(report, linkage: nil).contains { $0.hasPrefix("deleted test targets") })
        var gone = kept
        gone.key = TestKey(module: "GoneTests", suitePath: ["S"], name: "g()")
        gone.baseKey = gone.key
        let deleted = try Fixture.evaluate([Head.driftRow("s()"), kept, gone], context: context).report
        #expect(deleted.removedTargetRows == 1)
        let provenance = FindingsProvenance.lines(deleted, linkage: nil)
        #expect(provenance.contains { $0.hasPrefix("deleted test targets: their 1") })
    }

    @Test("SW-9: a target the head still declares, with every test of it removed, is no deleted target")
    func emptiedTargetIsNoDeletedTarget() throws {
        let emptied = (0..<3).map { index in
            var row = Fixture.row(.dropped, [.r00: .pass, .r10: .harnessIncompatible(reason: Head.drift)])
            row.key = TestKey(module: "FooTests", suitePath: ["S"], name: "t\(index)()")
            row.baseKey = row.key
            return row
        }
        var context = Head.context(Head.driftArms())
        // Without the head's targets nothing says that one was removed.
        #expect(try Fixture.evaluate(emptied, context: context).report.removedTargetRows == 0)
        context.headTestModules = ["FooTests"]
        let report = try Fixture.evaluate(emptied, context: context).report
        #expect(report.removedTargetRows == 0)
        #expect(!FindingsProvenance.lines(report, linkage: nil).contains { $0.hasPrefix("deleted test targets") })
        context.headTestModules = ["OtherTests"]
        #expect(try Fixture.evaluate(emptied, context: context).report.removedTargetRows == 3)
    }

    /// Each row's primary reason by test name.
    private static func reasons(_ outcome: FindingsOutcome) -> [String: String] {
        Dictionary(uniqueKeysWithValues: outcome.rows.map { row in
            (row.key.name, row.verdict?.primaryFinding.reason ?? "")
        })
    }
}
