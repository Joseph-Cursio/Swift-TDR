import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E97: a repaired file's DNC cell keeps the compiler's diagnostics, so X3's diagnostic hunks
/// (E46) see the names they quote. The planted fixture `x3-removed-with-api` found X3 never raised.
@Suite("Repair diagnostics: a DNC(unit) cell carries the compiler's text for X3 (EX-4, E46, E97)")
struct RepairDiagnosticsRegressionTests {
    private static let testFile = "Tests/ShopTests/LegacyTests.swift"

    private static let tests = """
        import Shop
        import Testing

        @Test func legacyTotal() {
            #expect(Price.legacyTotal([100, 250]) == 350)
        }

        @Test func otherTotal() {
            #expect(Price.sum([1]) == 1)
        }
        """

    private static let basePrice = """
        public enum Price {
            public static func discounted(_ cents: Int, percent: Int) -> Int {
                cents - cents * percent / 100
            }

            public static func legacyTotal(_ items: [Int]) -> Int {
                items.reduce(0, +)
            }
        }
        """

    private static let headPrice = """
        public enum Price {
            public static func discounted(_ cents: Int, percent: Int) -> Int {
                cents - cents * percent / 100
            }
        }
        """

    /// The base test tree after one repair round excluded `LegacyTests.swift`: one error in
    /// each test, as `SwiftBuildLogParser` reads them.
    private static func repairedState() -> WorkspaceState {
        var state = WorkspaceState()
        state.excluded = [testFile]
        let errors = [
            (line: 5, message: "type 'Price' has no member 'legacyTotal'"),
            (line: 9, message: "type 'Price' has no member 'sum'"),
        ]
        for error in errors {
            state.record(BuildError(
                path: testFile, line: error.line, column: 19, message: error.message, group: nil, isInPackage: true
            ))
        }
        return state
    }

    private static func side() -> SwiftRevisionAnalysis.Side {
        let sources = [SourceFile(path: testFile, contents: tests)]
        let package = LinkageFixture.package(manifest: nil, paths: [testFile])
        let snapshot = SwiftTestInventory.snapshot(of: sources, layout: package.layout)
        return SwiftRevisionAnalysis.Side(snapshot: snapshot, sources: sources, package: package)
    }

    @Test("The DNC(unit) issue's details are the diagnostics in the test's own span")
    func detailsInSpan() throws {
        let cells = SwiftMatrixPipeline.repairCells(Self.side(), state: Self.repairedState())
        let legacy = try #require(cells.first { $0.key.name == "legacyTotal()" }?.cell)
        #expect(legacy.outcome == .dncUnit)
        #expect(legacy.issues.map(\.message) == ["the test did not compile in this workspace and was left out (EX-4)"])
        #expect(legacy.issues.first?.details == ["\(Self.testFile):5: type 'Price' has no member 'legacyTotal'"])
    }

    @Test("X3's diagnostic hunks find the removed function the compiler names")
    func diagnosticHunksNameRemovedSymbol() throws {
        let cells = SwiftMatrixPipeline.repairCells(Self.side(), state: Self.repairedState())
        let legacy = try #require(cells.first { $0.key.name == "legacyTotal()" })
        let issues = try #require(legacy.cell?.issues)
        let hunks = LinkageFixture.hunks(
            path: "Sources/Shop/Price.swift", base: Self.basePrice, head: Self.headPrice, module: "Shop"
        )
        let removed = try #require(hunks.first { $0.baseSymbols.contains { $0.name == "legacyTotal" } })
        let input = SwiftDiagnosticInput(row: RowIdentity(key: legacy.key), issues: issues)
        let result = SwiftLinkage.diagnosticHunks([input], hunks: hunks)
        #expect(result == [RowDiagnosticHunks(key: legacy.key, hunks: [removed.id])])
    }

    @Test("Recorded messages are deduplicated across rounds and sorted by line, then message")
    func recordedOrder() {
        var state = WorkspaceState()
        for (line, message) in [(7, "b"), (3, "z"), (7, "a"), (7, "b"), (20, "outside")] {
            state.record(BuildError(path: "f", line: line, column: 1, message: message, group: nil, isInPackage: true))
        }
        #expect(state.diagnosticLines["f"] == [3, 7, 20])
        #expect(state.diagnostics(in: "f", spans: [LineSpan(start: 1, end: 10)]) == ["f:3: z", "f:7: a", "f:7: b"])
        #expect(state.diagnostics(in: "g", spans: [LineSpan(start: 1, end: 10)]).isEmpty)
    }

    @Test("A test left out alone is DNC(unit) with its error; the other tests of its file have no cell (E145)")
    func leftOutAlone() throws {
        var state = WorkspaceState()
        state.leftOut = [Self.testFile: [LineSpan(start: 4, end: 6)]]
        state.record(BuildError(
            path: Self.testFile, line: 5, column: 19, message: "no member", group: nil, isInPackage: true
        ))
        let cells = SwiftMatrixPipeline.repairCells(Self.side(), state: state)
        #expect(cells.map(\.key.name) == ["legacyTotal()"])
        #expect(cells.first?.cell?.outcome == .dncUnit)
        #expect(cells.first?.cell?.issues.first?.details == ["\(Self.testFile):5: no member"])
    }

    @Test("DNC(collateral) names the error that had its file left out: one outside the tests before one in a test")
    func collateralReason() throws {
        var state = WorkspaceState()
        state.excluded = [Self.testFile]
        let record = { (line: Int, message: String, state: inout WorkspaceState) in
            state.record(BuildError(
                path: Self.testFile, line: line, column: 1, message: message, group: nil, isInPackage: true
            ))
        }
        let other = { (state: WorkspaceState) in
            SwiftMatrixPipeline.repairCells(Self.side(), state: state).first { $0.key.name == "otherTotal()" }?.cell
        }
        record(5, "in the test", &state)
        let inTest = try #require(other(state))
        #expect(inTest.outcome == .dncCollateral)
        #expect(inTest.issues.first?.message.contains("for an error in ShopTests/legacyTotal() (EX-4)") == true)
        #expect(inTest.issues.first?.details == ["\(Self.testFile):5: in the test"])
        record(7, "outside", &state)
        let outside = try #require(other(state)?.issues.first)
        #expect(outside.message.contains("for an error in code outside its tests (EX-4)"))
        #expect(outside.location?.line == 7 && outside.details == ["\(Self.testFile):7: outside"])
    }
}
