import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D19: test-target membership and module come from the layout for every file; a file the
/// layout puts in no test target is not inventoried. ``SwiftTestInventory/snapshot(of:)``
/// keeps the convention.
@Suite("Inventory membership from the package layout (D19)")
struct InventoryTestModuleTests {
    private static let files = [
        SourceFile(path: "Tests/MuterTestCase.swift", contents: "class MuterTestCase: XCTestCase {}"),
        SourceFile(
            path: "Tests/Shell/ShellTests.swift",
            contents: "final class ShellTests: MuterTestCase { func testRun() {} }"
        ),
        SourceFile(path: "Tests/fixtures/Sample.swift", contents: "@Test func notATest() {}"),
        SourceFile(path: "AcceptanceTests/AccTests.swift", contents: "@Test func accepts() {}"),
    ]

    /// `muterTests` rooted at `Tests/` excluding `Tests/fixtures`, and `AcceptanceTests`.
    private static func testModule(_ path: String) -> String? {
        if path.hasPrefix("Tests/fixtures/") { return nil }
        if path.hasPrefix("Tests/") { return "muterTests" }
        if path.hasPrefix("AcceptanceTests/") { return "AcceptanceTests" }
        return nil
    }

    @Test("Modules come from the layout; excluded files are not inventoried; one target is read as a whole")
    func layoutModules() {
        let snapshot = SwiftTestInventory.snapshot(of: Self.files, testModule: Self.testModule)
        #expect(snapshot.entries.map(\.key.description) == [
            "AcceptanceTests/accepts()",
            "muterTests.ShellTests/testRun",
        ])
        #expect(snapshot.notes.isEmpty)
    }

    @Test("The conventional layout gives the same snapshot as snapshot(of:)")
    func conventionalLayout() {
        let viaLayout = SwiftTestInventory.snapshot(of: Self.files, layout: .conventional)
        #expect(viaLayout == SwiftTestInventory.snapshot(of: Self.files))
        // By convention `Tests/fixtures` is a target and `Tests/MuterTestCase.swift` is in none,
        // so ShellTests' superclass is outside its target (D21's assumption).
        #expect(viaLayout.entries.map(\.key.description) == [
            "Shell.ShellTests/testRun",
            "fixtures/notATest()",
        ])
        #expect(viaLayout.notes == ["assumed XCTestCase subclasses (superclass outside the target): 1 class (D21)"])
    }
}
