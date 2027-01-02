@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

/// X6 (E155): a test that the pull request removed with its whole test target.
@Suite("E155: X6 on a test whose target was removed")
struct RemovedTargetTests {
    static let cases: [RuleCase] = [
        removed("X6", .dropped, [.r00: .pass, .r10: harness]),
        removed("X6 on a silenced test", .silenced, [.r00: .pass, .r10: harness]),
        removed("X6 where the head doesn't build either", .dropped, [.r00: .pass, .r10: .dncTarget]),
        removed("X6 at tier 0", .dropped, [.r00: .pass]).tier(.zero),
        removed("X6 under B1", .dropped, [.r00: .dncTarget]).baseBroken(),
        RuleCase(
            "No X6 where the target stays", Fixture.row(.dropped, [.r00: .pass, .r10: harness]), primary: .h01,
            absent: [.x06]
        ).with { $0.context.headTestModules = ["LibTests"] },
        RuleCase(
            "No X6 where the targets aren't known", Fixture.row(.dropped, [.r00: .pass, .r10: harness]),
            primary: .h01, absent: [.x06]
        ),
        RuleCase(
            "No X6 on a test that moved to another target", Fixture.row(.supportAffected, [
                .r00: .pass, .r10: harness, .r01: harness, .r11: .pass,
            ]), primary: .h01, absent: [.x06]
        ).with { $0.context.headTestModules = ["OtherTests"] },
    ]

    private static let harness = Outcome.harnessIncompatible(reason: "LibTests: target-missing (SW-9)")

    private static func removed(_ name: String, _ changeClass: ChangeClass, _ cells: [Arm: Outcome]) -> RuleCase {
        RuleCase(name, Fixture.row(changeClass, cells), primary: .x06, absent: [.x01, .x1r, .x02, .x03, .x04, .x05])
            .at(.suspicious)
            .with { $0.context.headTestModules = [] }
    }

    @Test("Always: whatever the cells, the tier, the channel, and with a base that is broken")
    func always() throws {
        let table = try RuleTable.standard()
        var judged = 0
        for setting in EnumerationSetting.all where [.dropped, .silenced].contains(setting.variant.changeClass) {
            let judge = RowJudge(table: table, context: setting.context)
            for cross in EnumerationSpace.crossFacts(setting.variant.changeClass) where cross.targetIsRemoved {
                for tuple in setting.tuples {
                    let verdict = judge.verdict(setting.row(tuple), cross: cross)
                    #expect(verdict.primary == .x06 && verdict.level == .suspicious, "\(setting.describe(tuple))")
                    judged += 1
                }
            }
        }
        #expect(judged > 1_000)
    }

    @Test("A target's tests share one line, whatever code they name and whatever they gave")
    func oneLine() throws {
        let links = ["a()": [Fixture.hunk("Sources/Lib/A.swift", 1, 2)]]
        var context = Fixture.context(linkage: Fixture.linkage(links))
        context.headTestModules = ["OtherTests"]
        let rows = [
            Fixture.row(.dropped, [.r00: .pass, .r10: Self.harness], name: "a()"),
            Fixture.row(.dropped, [.r00: .fail(site: .assertion), .r10: Self.harness], name: "b()"),
            Fixture.row(.silenced, [.r00: .pass, .r10: Self.harness], name: "c()"),
        ]
        let report = try ReportFixture.report(rows, context: context)
        #expect(report.findings?.groups.map(\.count) == [3])
        #expect(MatrixRenderer.text(report, all: false).contains("X6 ×3 Its test target was removed · LibTests"))
    }

    @Test("A test that is switched off in another target says which one it was in, and no other test does")
    func formerTarget() throws {
        var moved = Fixture.row(.silenced, [.r00: .pass, .r10: Self.harness])
        moved.baseKey = moved.key
        moved.key = TestKey(module: "OtherTests", suitePath: ["S"], name: "t()")
        moved.headKey = moved.key
        var context = Fixture.context()
        context.headTestModules = ["OtherTests"]
        let finding = try #require(Fixture.verdict(moved, context: context).primaryFinding)
        #expect(finding.rule == .x06 && finding.remarks.map(\.text) == ["it was in LibTests"])
        let gone = Fixture.row(.dropped, [.r00: .pass, .r10: Self.harness])
        #expect(try #require(Fixture.verdict(gone, context: context).primaryFinding).remarks.isEmpty)
    }

    @Test("Tests of a removed target share its line wherever they are now, and one that moved and runs isn't counted")
    func movedTests() throws {
        func moved(_ changeClass: ChangeClass, to module: String) -> MatrixRow {
            var row = Fixture.row(changeClass, [.r00: .pass, .r10: Self.harness, .r01: Self.harness, .r11: .pass])
            row.baseKey = row.key
            row.key = TestKey(module: module, suitePath: ["S"], name: "t()")
            row.headKey = row.key
            return row
        }
        var context = Fixture.context()
        context.headTestModules = ["OtherTests", "MoreTests"]
        let rows = [
            moved(.silenced, to: "OtherTests"), moved(.silenced, to: "MoreTests"),
            moved(.supportAffected, to: "OtherTests"),
        ]
        let report = try Fixture.evaluate(rows, context: context).report
        #expect(report.removedTargetRows == 2)
        #expect(report.groups.filter { $0.rule == .x06 }.map(\.count) == [2])
    }

    @Test("The known-flaky list doesn't quiet it: no result changed")
    func knownFlaky() throws {
        var context = Fixture.withoutTestTargets
        context.knownFlaky = ["LibTests.S/t()"]
        let row = Fixture.row(.dropped, [.r00: .pass, .r10: Self.harness])
        #expect(try Fixture.verdict(row, context: context).primary == .x06)
    }
}
