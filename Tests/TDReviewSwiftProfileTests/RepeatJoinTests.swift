import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// EX-5, E128: the later runs of a cell are counted against how many the settings ask for.
@Suite("EX-5: the later runs join their cells")
struct RepeatJoinTests {
    @Test("A cell with a run missing doesn't count its runs as alike", arguments: [(2, 3), (1, 1)])
    func missingRun(given: Int, alike: Int) throws {
        let key = TestKey(module: "T", suitePath: [], name: "a()")
        let fail = CellResult(outcome: .fail(site: .assertion))
        let row = MatrixRow(
            key: key, baseKey: key, headKey: key, changeClass: .unchanged, framework: "swift-testing", file: "T.swift",
            cells: [ArmCell(arm: .r00, cell: CellResult(outcome: .pass)), ArmCell(arm: .r11, cell: fail)]
        )
        let joined = SwiftMatrixPipeline.joined(
            [row], repeats: [.r11: [row.identity: Array(repeating: fail, count: given)]],
            settings: ArmSettings(scratchRoot: "/tmp", repetitions: 3), tier: .zero
        )
        let cells = try #require(joined.first).cells
        #expect(cells.map(\.runs) == [1, alike])
        #expect(joined.first?.repeated == true)
    }
}
