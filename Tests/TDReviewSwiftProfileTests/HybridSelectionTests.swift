import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// EX-2: a hybrid runs only the rows meaningful in it, so its selection is bounded by the
/// non-unchanged rows, and a test repair or the overlay already gave a cell is not run again.
@Suite("A hybrid's selection: the meaningful rows, less the preassigned ones (EX-2)")
struct HybridSelectionTests {
    private static func key(_ name: String) -> TestKey {
        TestKey(module: "AppTests", suitePath: [], name: name)
    }

    private static func row(_ name: String, _ changeClass: ChangeClass) -> MatrixRow {
        let key = key(name)
        return MatrixRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: changeClass == .dropped ? nil : key,
            changeClass: changeClass,
            framework: "swift-testing",
            file: "Tests/AppTests/T.swift",
            cells: []
        )
    }

    /// 50 Unchanged rows, one each of New, Support-affected and Dropped, and a
    /// Modified-assertive row whose key repair already gave DNC.
    private static let rows: [MatrixRow] = (0..<50).map { row("unchanged\($0)()", .unchanged) } + [
        row("added()", .new),
        row("support()", .supportAffected),
        row("removed()", .dropped),
        row("dnc()", .modifiedAssertive),
    ]

    private static let preassigned = [
        TestRunResult(
            key: key("dnc()"), runnerID: "AppTests.dnc()", file: nil, cell: CellResult(outcome: .dncUnit)
        ),
    ]

    private static func selected(_ arm: Arm, full: Bool = false) -> [String] {
        SwiftMatrixPipeline.selectedRows(rows, hybrid: arm, preassigned: preassigned, hybridFull: full)
            .map(\.key.name)
    }

    @Test("EX-2: R01 runs the New and Support-affected rows, never an Unchanged or preassigned one")
    func r01() {
        #expect(Self.selected(.r01) == ["added()", "support()"])
    }

    @Test("EX-2: R10 runs the Support-affected and Dropped rows, never an Unchanged or preassigned one")
    func r10() {
        #expect(Self.selected(.r10) == ["support()", "removed()"])
    }

    @Test("EX-2: --hybrid-full selects every row with a key in the arm, still less the preassigned one")
    func hybridFull() {
        let unchanged = (0..<50).map { "unchanged\($0)()" }
        #expect(Self.selected(.r01, full: true) == unchanged + ["added()", "support()"])
        #expect(Self.selected(.r10, full: true) == unchanged + ["support()", "removed()"])
    }
}
