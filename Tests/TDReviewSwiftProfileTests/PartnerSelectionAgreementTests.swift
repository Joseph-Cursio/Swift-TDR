import Foundation
@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E92 (EX-6): the header's partner clause, the partner's provenance line and its JSON `selection`
/// read the same ``SelectionRerun``, so they agree in every case: the selection ran; the partner's own
/// tree did not rebuild when written back; the partner was marked INFRA after running it (EX-10); the
/// partner was INFRA, build-failed or not run before the selection; the hybrid was skipped (E88).
@Suite("The partner's selection rerun agrees across the clause, the provenance and the JSON (E92)")
struct PartnerSelectionAgreementTests {
    private typealias Shared = SkippedHybridDisclosureTests

    /// One case: the hybrid's result, the partner's, and whether the partner ran the selection.
    struct Case: CustomTestStringConvertible, Sendable {
        var name: String
        var hybrid: ArmResult
        var partner: ArmResult
        var ran: Bool
        var testDescription: String { name }
    }

    private static let ranHybrid = ArmResult(
        arm: .r10, status: .ran, tests: [Shared.result("n1()", .pass)],
        selection: SelectionSummary(hybrid: .r10, keys: [Shared.key("n1()")], isFull: false)
    )

    private static func notRebuilt(status: ArmStatus) -> ArmResult {
        var partner = Shared.partner(.r00, for: ranHybrid, status: status)
        partner.selectionTests = partner.selectionTests.map { test in
            var failed = test
            failed.cell = CellResult(outcome: SelectionRerun.swapBackFailure(.r00))
            return failed
        }
        return partner
    }

    static let cases: [Case] = [
        Case(name: "selection ran", hybrid: ranHybrid, partner: Shared.partner(.r00, for: ranHybrid), ran: true),
        Case(name: "own tree not rebuilt", hybrid: ranHybrid, partner: notRebuilt(status: .ran), ran: false),
        Case(name: "not rebuilt, then INFRA", hybrid: ranHybrid, partner: notRebuilt(status: .infra), ran: false),
        Case(
            name: "ran, then INFRA (EX-10)", hybrid: ranHybrid,
            partner: Shared.partner(.r00, for: ranHybrid, status: .infra), ran: true
        ),
        Case(name: "partner INFRA", hybrid: ranHybrid, partner: ArmResult(arm: .r00, status: .infra), ran: false),
        Case(
            name: "partner build-failed", hybrid: ranHybrid, partner: ArmResult(arm: .r00, status: .buildFailed),
            ran: false
        ),
        Case(name: "partner not run", hybrid: ranHybrid, partner: ArmResult(arm: .r00, status: .notRun), ran: false),
        Case(
            name: "hybrid skipped",
            hybrid: ArmResult(
                arm: .r10, status: .ran,
                statusDetail: "no row is meaningful in R10, so its test tree was not swapped in (EX-2)"
            ),
            partner: ArmResult(arm: .r00, status: .ran), ran: false
        ),
    ]

    @Test("E92: the clause, the provenance line and the JSON selection agree", arguments: cases)
    func agreement(_ example: Case) throws {
        let rows = [Shared.row("n1()", .new)]
        let clause = try #require(HybridSelectionDisclosure.line(example.hybrid, partner: example.partner, rows: rows))
        let details = MatrixRenderer.armDetailLines(example.partner)
        let entry = PRReportDocument.ArmEntry(example.partner)
        #expect(clause.contains("R00 ran the same selection") == example.ran)
        #expect(clause.contains("ran no selection for it") == !example.ran)
        #expect(details.contains("    selection run for R10: 1 test(s) (EX-6)") == example.ran)
        #expect((entry.selection != nil) == example.ran)
        // The rows compare the partner's selection cells only while both arms still read ran (EX-10).
        let compared = example.ran && example.partner.status == .ran && example.hybrid.status == .ran
        #expect(clause.contains("those rows compare its selection cells") == compared)
        let infra = clause.contains("did not rebuild with its own test tree written back")
        let notRebuiltLine = details.contains { line in
            line.hasPrefix("    no selection run for R10: ") && line.contains("read INFRA")
        }
        #expect(notRebuiltLine == infra)
        for line in details + [clause] {
            #expect(DenyList.violations(in: line).isEmpty)
        }
    }

    @Test("E92: the pipeline's swap-back failure reads as no selection run in the provenance and the JSON")
    func pipelineSwapBackFailed() throws {
        let root = try Shared.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        var context = Shared.context(root: root)
        // R10's tree is on disk in the head workspace and no overlay plan exists to swap R11's back.
        var workspace = Shared.workspace(.head, at: root)
        workspace.testsOnDisk = .base
        context.workspaces[.head] = workspace
        context.results[.r11] = ArmResult(arm: .r11, status: .ran)
        context.runners[.r11] = SwiftMatrixPipeline.runner(for: .r11, packageRoot: root, context: context)
        context.results[.r01] = ArmResult(
            arm: .r01, status: .ran, tests: [Shared.result("n1()", .pass)],
            selection: SelectionSummary(hybrid: .r01, keys: [Shared.key("n1()")], isFull: false)
        )
        context.selections[.r01] = TestSelection(
            rowKeys: [Shared.key("n1()")], swiftTesting: [.init("n1()", key: Shared.key("n1()"))], xctest: []
        )
        SwiftMatrixPipeline.runPartnerSelection(.r11, for: .r01, context: &context)
        let partner = try #require(context.results[.r11])
        #expect(SelectionRerun(partner) == .notRebuilt(try #require(partner.selection)))
        #expect(MatrixRenderer.armDetailLines(partner) == [
            "    no selection run for R01: R11 did not rebuild with its own test tree written back, so its 1 selection "
                + "test(s) read INFRA (EX-6)",
        ])
        #expect(PRReportDocument.ArmEntry(partner).selection == nil)
    }
}
