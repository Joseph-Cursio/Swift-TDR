@testable import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E92 (EX-6, EX-10): the header's partner clause says what the matrix's selection rows read in the
/// pure partner, after EX-10's fingerprint check. A partner it marks INFRA gives those rows INFRA, and
/// a partner beside a hybrid it marks INFRA gives them its full-run cells; neither compares the
/// partner's selection cells, which the clause had said whenever the partner had run the selection.
/// The reachable pair is R01 and R11: R00, when it ran, is the reference and is never marked.
@Suite("The partner clause after EX-10's fingerprint check (E92)")
struct PartnerClauseFingerprintTests {
    private typealias Shared = SkippedHybridDisclosureTests

    /// One run: which arms' fingerprints differ from R00's, and whether R11's tree rebuilt.
    struct Case: CustomTestStringConvertible, Sendable {
        var name: String
        var r01Differs: Bool
        var r11Differs: Bool
        var rebuilt: Bool
        var clause: String
        var testDescription: String { name }
    }

    private static let ran = "R11 ran the same selection"
    private static let notRebuilt = "R11 did not rebuild with its own test tree written back, so it ran no selection "
        + "for it"

    static let cases: [Case] = [
        Case(
            name: "both compared", r01Differs: false, r11Differs: false, rebuilt: true,
            clause: ran + ", and those rows compare its selection cells (EX-6)"
        ),
        Case(
            name: "R11 marked INFRA after its rerun", r01Differs: false, r11Differs: true, rebuilt: true,
            clause: ran + ", but it is infra (EX-10), so those rows read INFRA in it, not its selection cells (EX-6)"
        ),
        Case(
            name: "R01 marked INFRA", r01Differs: true, r11Differs: false, rebuilt: true,
            clause: ran + ", but R01 is infra (EX-10), so those rows read INFRA in R01 and R11's full-run cells, "
                + "not its selection cells (EX-6)"
        ),
        Case(
            name: "both marked INFRA", r01Differs: true, r11Differs: true, rebuilt: true,
            clause: ran + ", but both arms are infra (EX-10), so those rows read INFRA in both (EX-6)"
        ),
        Case(
            name: "not rebuilt, R01 marked INFRA", r01Differs: true, r11Differs: false, rebuilt: false,
            clause: notRebuilt + "; R01 is infra (EX-10), so those rows read INFRA in R01 and R11's full-run "
                + "cells (EX-6)"
        ),
        Case(
            name: "not rebuilt, compared", r01Differs: false, r11Differs: false, rebuilt: false,
            clause: notRebuilt + " and those rows read INFRA in it (EX-6)"
        ),
    ]

    private static func fingerprint(differs: Bool) -> EnvironmentFingerprint {
        EnvironmentFingerprint(["locale": differs ? "de_DE" : "en_US", "toolchain": "6.4"])
    }

    /// The arms after ``SwiftMatrixPipeline/comparability(_:)``, in tier order.
    private static func arms(_ example: Case) -> [ArmResult] {
        let selection = SelectionSummary(hybrid: .r01, keys: [Shared.key("n1()")], isFull: false)
        let selected = example.rebuilt ? Outcome.fail(site: .assertion) : SelectionRerun.swapBackFailure(.r11)
        return SwiftMatrixPipeline.comparability([
            ArmResult(arm: .r00, status: .ran, fingerprint: fingerprint(differs: false)),
            ArmResult(
                arm: .r01, status: .ran, tests: [Shared.result("n1()", .pass)],
                fingerprint: fingerprint(differs: example.r01Differs), selection: selection
            ),
            ArmResult(
                arm: .r11, status: .ran, tests: [Shared.result("n1()", .pass)],
                fingerprint: fingerprint(differs: example.r11Differs), selection: selection,
                selectionTests: [Shared.result("n1()", selected)]
            ),
        ])
    }

    @Test("E92: the clause says what the matrix's R11 cell for the selection row reads", arguments: cases)
    func clauseMatchesMatrix(_ example: Case) throws {
        let arms = Self.arms(example)
        let rows = [Shared.row("n1()", .new)]
        let hybrid = try #require(arms.first { $0.arm == .r01 })
        let partner = try #require(arms.first { $0.arm == .r11 })
        let line = try #require(HybridSelectionDisclosure.line(hybrid, partner: partner, rows: rows))
        #expect(line == "R01 ran 1 test(s), the rows meaningful in it (EX-2); " + example.clause)
        #expect(DenyList.violations(in: line).isEmpty)

        let classified = ClassifiedRow(
            key: Shared.key("n1()"), baseKey: nil, headKey: Shared.key("n1()"), changeClass: .new,
            framework: SwiftArmRunner.swiftTesting, file: "Tests/LibTests/T.swift"
        )
        let classification = ClassificationResult(rows: [classified], changedPaths: [], disclosures: [], warnings: [])
        let row = try #require(MatrixBuilder(tier: .one, arms: arms).rows(for: classification).first)
        let cell = try #require(row.cells.first { $0.arm == .r11 })
        let comparesSelection = cell.run == .selection && cell.cell.outcome != SelectionRerun.swapBackFailure(.r11)
        #expect(line.contains("compare its selection cells") == comparesSelection)
        #expect(line.contains("R11's full-run cells") == (cell.run == .full && cell.cell.outcome == .pass))
        if case .infra = cell.cell.outcome {
            #expect(line.contains("read INFRA in it") || line.contains("read INFRA in both"))
        }
    }
}
