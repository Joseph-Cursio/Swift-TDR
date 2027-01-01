import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E106 (amends E8, SW-11): a failure inside an assertion helper a test folds reads at the
/// assertion, and a diagnostic inside it gives that test DNC(unit).
@Suite("Assertion helpers: failure sites and DNC(unit) (E106, NO-3, SW-11)")
struct FoldedHelperSiteTests {
    private static let file = "Tests/ShopTests/MathTests.swift"
    private static let extensionFile = "Tests/ShopTests/MathTests+Checks.swift"

    /// Line 4 is inside `check` (folded into `testOne`); line 7 inside `shared`, which setUp also
    /// calls, so it stays support.
    private static let source = """
        import XCTest
        final class MathTests: XCTestCase {
            func check(_ value: Int) {
                XCTAssertEqual(value * 2, 4)
            }
            func shared(_ value: Int) {
                XCTAssertEqual(value, 2)
            }
            override func setUp() { shared(2) }
            func testOne() { check(2); shared(2) }
            func testOther() { XCTAssertTrue(true) }
        }
        """

    private static func side(_ files: [String: String]) -> SwiftRevisionAnalysis.Side {
        let sources = files.keys.sorted().map { SourceFile(path: $0, contents: files[$0] ?? "") }
        let package = LinkageFixture.package(manifest: nil, paths: files.keys.sorted())
        let snapshot = SwiftTestInventory.snapshots(
            base: sources, baseLayout: package.layout, head: sources, headLayout: package.layout
        ).head
        return SwiftRevisionAnalysis.Side(snapshot: snapshot, sources: sources, package: package)
    }

    private static func key(_ name: String, in side: SwiftRevisionAnalysis.Side) throws -> TestKey {
        try #require(side.snapshot.entries.first { $0.key.name == name }).key
    }

    @Test("A helper line reads assertion for its folding caller; outside for other tests and a support-kept helper")
    func failureSites() throws {
        let side = Self.side([Self.file: Self.source])
        let locator = side.locator
        let one = try Self.key("testOne", in: side)
        let other = try Self.key("testOther", in: side)
        let inCheck = IssueLocation(path: Self.file, line: 4)
        let inShared = IssueLocation(path: Self.file, line: 7)
        #expect(locator.site(of: inCheck, test: one, file: nil) == .assertion)
        #expect(locator.site(of: inCheck, test: one, file: Self.file) == .assertion)
        #expect(locator.site(of: inCheck, test: other, file: nil) == .outside)
        #expect(locator.site(of: inShared, test: one, file: nil) == .outside)
        #expect(locator.site(of: IssueLocation(path: "Tests/ShopTests/Other.swift", line: 4), test: one, file: nil)
            == .outside)
    }

    @Test("A diagnostic in a folded helper gives its caller DNC(unit); the other test stays DNC(collateral)")
    func dncUnitSameFile() throws {
        let side = Self.side([Self.file: Self.source])
        var state = WorkspaceState()
        state.excluded = [Self.file]
        state.record(BuildError(path: Self.file, line: 4, column: 9, message: "boom", group: nil, isInPackage: true))
        let cells = SwiftMatrixPipeline.repairCells(side, state: state)
        let one = try #require(cells.first { $0.key.name == "testOne" }?.cell)
        let other = try #require(cells.first { $0.key.name == "testOther" }?.cell)
        #expect(one.outcome == .dncUnit)
        #expect(one.issues.first?.details == ["\(Self.file):4: boom"])
        #expect(other.outcome == .dncCollateral)
    }

    @Test("A diagnostic in a folded helper declared in another excluded file gives DNC(unit) too")
    func dncUnitOtherFile() throws {
        let side = Self.side([
            Self.file: """
                import XCTest
                final class MathTests: XCTestCase {
                    func testOne() { check(2) }
                    func testOther() { XCTAssertTrue(true) }
                }
                """,
            Self.extensionFile: """
                import XCTest
                extension MathTests {
                    func check(_ value: Int) {
                        XCTAssertEqual(value * 2, 4)
                    }
                }
                """,
        ])
        var state = WorkspaceState()
        state.excluded = [Self.file, Self.extensionFile]
        state.record(BuildError(
            path: Self.extensionFile, line: 4, column: 9, message: "boom", group: nil, isInPackage: true
        ))
        let cells = SwiftMatrixPipeline.repairCells(side, state: state)
        let one = try #require(cells.first { $0.key.name == "testOne" }?.cell)
        let other = try #require(cells.first { $0.key.name == "testOther" }?.cell)
        #expect(one.outcome == .dncUnit)
        #expect(one.issues.first?.details == ["\(Self.extensionFile):4: boom"])
        #expect(other.outcome == .dncCollateral)
    }
}
