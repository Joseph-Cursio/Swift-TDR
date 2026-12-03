@testable import RevidCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)
private let failOutside = Outcome.fail(site: .outside)

/// E106: what folding an assertion helper changes in the findings. swift-numerics 352's cells read
/// M3 once its helpers fold (they read S3, most-suspicious, as support), and a helper loosened to
/// mask a regression reads M4 (suspicious), one level below S3: the level drop E106 records.
@Suite("Assertion helpers in the findings (E106)")
struct FoldedHelperFindingsTests {
    private static let helperCause = SupportCause(
        kind: .helper,
        path: "Tests/ComplexTests/ElementaryFunctionTests.swift"
    )

    @Test("352's cells: folded, the row reads M3 (verify); as support it read S3 (most-suspicious)")
    func numerics352() throws {
        let folded = Fixture.row(
            .modifiedAssertive, [.r00: .pass, .r10: failA, .r01: failA, .r11: .pass],
            framework: "xctest", facts: RowFacts(direction: .changed, flags: [.foldedHelper])
        )
        let support = Fixture.row(
            .supportAffected, [.r00: .pass, .r10: failOutside, .r01: failOutside, .r11: .pass],
            framework: "xctest", facts: RowFacts(supportCauses: [Self.helperCause])
        )
        let foldedVerdict = try Fixture.verdict(folded)
        #expect(foldedVerdict.primary == .m03)
        #expect(foldedVerdict.level == .verify)
        #expect(!foldedVerdict.findings.contains { $0.rule == .s03 })
        let supportVerdict = try Fixture.verdict(support)
        #expect(supportVerdict.primary == .s03)
        #expect(supportVerdict.level == .mostSuspicious)
    }

    @Test("A helper loosened to mask a regression: folded it reads M4 (suspicious), as support S3")
    func maskedRegressionLevelDrop() throws {
        let cells: [Arm: Outcome] = [.r00: .pass, .r10: failA, .r01: .pass, .r11: .pass]
        let folded = Fixture.row(
            .modifiedAssertive, cells, facts: RowFacts(direction: .looser, flags: [.foldedHelper])
        )
        let support = Fixture.row(.supportAffected, cells, facts: RowFacts(supportCauses: [Self.helperCause]))
        let foldedVerdict = try Fixture.verdict(folded)
        #expect(foldedVerdict.primary == .m04)
        #expect(foldedVerdict.level == .suspicious)
        #expect(try Fixture.verdict(support).primary == .s03)
    }
}
