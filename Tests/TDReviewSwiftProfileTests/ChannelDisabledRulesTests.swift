import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// NO-4's acceptance on the Swift profile's own channel flags (§11.2, E40).
@Suite("NO-4: the Swift channels' disabled rules")
struct ChannelDisabledRulesTests {
    private static func row(framework: String) -> MatrixRow {
        let key = TestKey(module: "LibTests", suitePath: ["S"], name: "t()")
        return MatrixRow(
            key: key, baseKey: key, headKey: key, changeClass: .unchanged, framework: framework,
            file: "Tests/LibTests/S.swift",
            cells: Arm.allCases.map { ArmCell(arm: $0, cell: CellResult(outcome: .pass)) }, facts: RowFacts()
        )
    }

    @Test("XCTest rows list U6, U7, U9, U10, N5, N6, N7 and X5; Swift Testing rows list nothing")
    func xctestRows() throws {
        let context = FindingsContext(
            tier: .two, arms: [], capabilities: SwiftChannelCapabilities.byFramework(), baseBroken: nil
        )
        let rows = [Self.row(framework: "xctest"), Self.row(framework: "swift-testing")]
        let disabled = DisabledRules.list(rows: rows, context: context)
        let xctest = try #require(disabled.first { $0.scope == "xctest rows" })
        #expect(Set(xctest.rules) == [.u06, .u07, .u09, .u10, .n05, .n06, .n07, .x05])
        #expect(!disabled.contains { $0.scope == "swift-testing rows" })
    }
}
