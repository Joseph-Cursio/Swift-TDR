import Foundation
@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E92 (EX-6): the provenance says the pure partner ran a hybrid's selection only when it did. A
/// partner that did not run its own tests (R11 build-failed beside an R01 that ran) or whose own
/// tree did not rebuild is named with what happened instead.
@Suite("The partner's selection rerun in the provenance (E92)")
struct HybridPartnerDisclosureTests {
    private typealias Shared = SkippedHybridDisclosureTests

    /// A hybrid that ran the one new row `n1()` of three, the other two preassigned DNC (or all, `partial: false`).
    private static func ranHybrid(_ arm: Arm, partial: Bool) -> ArmResult {
        let tests = [Shared.result("n1()", .pass)] + (partial ? [Shared.result("n2()", .dncUnit)] : [])
        return ArmResult(
            arm: arm, status: .ran, tests: tests,
            selection: SelectionSummary(hybrid: arm, keys: [Shared.key("n1()")], isFull: false)
        )
    }

    @Test("E92: a partner that did not run names its status, not a selection it never ran",
          arguments: [(Arm.r01, Arm.r11, ArmStatus.buildFailed), (.r10, .r00, .infra), (.r01, .r11, .notRun)])
    func partnerDidNotRun(hybrid: Arm, pure: Arm, status: ArmStatus) {
        let full = [Shared.row("n1()", .supportAffected)]
        let partialRows = full + [Shared.row("n2()", .supportAffected)]
        let partner = ArmResult(arm: pure, status: status, statusDetail: "x")
        let clause = "\(pure.rawValue) is \(status.rawValue), so it ran no selection for it (EX-6)"
        let whole = HybridSelectionDisclosure.line(Self.ranHybrid(hybrid, partial: false), partner: partner, rows: full)
        #expect(whole == "\(hybrid.rawValue) ran 1 test(s), the rows meaningful in it (EX-2); " + clause)
        let partial = HybridSelectionDisclosure.line(
            Self.ranHybrid(hybrid, partial: true), partner: partner, rows: partialRows
        )
        #expect(partial == "\(hybrid.rawValue) ran 1 of the 2 row(s) meaningful in it (EX-2); the other 1 were not "
            + "run: 1 read DNC after repair (EX-4); " + clause)
        for line in [whole, partial].compactMap(\.self) {
            #expect(!line.contains(Shared.staleSentence))
            #expect(DenyList.violations(in: line).isEmpty)
        }
        let absent = HybridSelectionDisclosure.line(Self.ranHybrid(hybrid, partial: false), partner: nil, rows: full)
        #expect(absent?.hasSuffix("; \(pure.rawValue) did not run, so it ran no selection for it (EX-6)") == true)
    }

    @Test("E92: a partner whose own tree did not rebuild ran no selection; its selection cells read INFRA")
    func partnerSwapBackFailed() throws {
        let rows = [Shared.row("n1()", .new)]
        let r01 = Self.ranHybrid(.r01, partial: false)
        var r11 = Shared.partner(.r11, for: r01)
        r11.selectionTests = r11.selectionTests.map { test in
            var failed = test
            failed.cell = CellResult(outcome: SelectionRerun.swapBackFailure(.r11))
            return failed
        }
        let line = try #require(HybridSelectionDisclosure.line(r01, partner: r11, rows: rows))
        #expect(line == "R01 ran 1 test(s), the rows meaningful in it (EX-2); R11 did not rebuild with its own test "
            + "tree written back, so it ran no selection for it and those rows read INFRA in it (EX-6)")
        #expect(DenyList.violations(in: line).isEmpty)
        // A partner that ran the selection and was marked INFRA afterwards (EX-10's fingerprint check) did run
        // it, but those rows read INFRA in it, not its selection cells (`PartnerClauseFingerprintTests`).
        let marked = Shared.partner(.r11, for: r01, status: .infra)
        #expect(HybridSelectionDisclosure.line(r01, partner: marked, rows: rows)?.hasSuffix(
            "R11 ran the same selection, but it is infra (EX-10), so those rows read INFRA in it, not its selection "
                + "cells (EX-6)"
        ) == true)
    }

    @Test("E92: R11 did not build, R01 ran its selection: the pipeline records no partner selection and says so")
    func pipelinePartnerBuildFailed() throws {
        let root = try Shared.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        var context = Shared.context(root: root)
        context.results[.r11] = ArmResult(arm: .r11, status: .buildFailed, statusDetail: "swift build failed")
        context.workspaces[.head] = Shared.workspace(.head, at: root)
        let r01 = Self.ranHybrid(.r01, partial: false)
        context.results[.r01] = r01
        context.selections[.r01] = TestSelection(
            rowKeys: [Shared.key("n1()")], swiftTesting: [.init("n1()", key: Shared.key("n1()"))], xctest: []
        )
        SwiftMatrixPipeline.runPartnerSelection(.r11, for: .r01, context: &context)
        let partner = try #require(context.results[.r11])
        #expect(partner.selection == nil)
        let lines = SwiftMatrixPipeline.runDisclosures(
            tier: .one, arms: [partner, r01], rows: [Shared.row("n1()", .new)], analysis: context.analysis
        )
        #expect(lines.contains("R01 ran 1 test(s), the rows meaningful in it (EX-2); R11 is build-failed, so it ran "
            + "no selection for it (EX-6)"))
        #expect(!lines.contains { $0.contains(Shared.staleSentence) })
    }
}
