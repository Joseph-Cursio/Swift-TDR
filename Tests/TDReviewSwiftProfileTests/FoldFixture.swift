import TDReviewCore
import TDReviewSwiftProfile

/// E106: one revision's tests read as classification reads them (both sides the same), by key.
enum FoldFixture {
    /// The `Tests/AppTests/` files `files` (`[path: contents]`) as sources, in path order.
    static func sources(_ files: [String: String]) -> [SourceFile] {
        files.keys.sorted().map { SourceFile(path: $0, contents: files[$0] ?? "") }
    }

    /// The snapshot classification reads for `files` at both revisions.
    static func snapshot(_ files: [String: String]) -> InventorySnapshot {
        let sources = sources(files)
        return SwiftTestInventory.snapshots(base: sources, head: sources).head
    }

    /// Each test's folded helpers (spelled names), by key description.
    static func folds(_ files: [String: String]) -> [String: [String]] {
        let entries = snapshot(files).entries
        let pairs = entries.map { ($0.key.description, $0.fold?.helpers.map(\.name) ?? []) }
        return Dictionary(pairs) { first, _ in first }
    }

    /// ``folds(_:)`` of one file, `Tests/AppTests/A.swift`.
    static func folds(_ source: String) -> [String: [String]] {
        folds([path: source])
    }

    /// Every helper any test folds.
    static func folded(_ source: String) -> Set<String> {
        Set(folds(source).values.flatMap(\.self))
    }

    static let path = "Tests/AppTests/A.swift"

    // MARK: The MathTests class

    static let mathPath = "Tests/AppTests/MathTests.swift"
    static let mathHelper = "func check(_ value: Int) { XCTAssertEqual(value * 2, 4) }"

    /// An XCTest class with the helper `helper` (a declaration), `testOne` (body `one`) and
    /// `testOther`, which does not call the helper; `extra` goes after the class.
    static func mathTests(_ helper: String = mathHelper, one: String = "check(2)", extra: String = "") -> String {
        """
        import XCTest
        final class MathTests: XCTestCase {
            \(helper)
            func testOne() { \(one) }
            func testOther() { XCTAssertTrue(1 < 2) }
        }
        \(extra)
        """
    }

    /// `base` → `head` as ``mathPath``.
    static func classifyMath(_ base: String, _ head: String) -> ClassificationResult {
        RevisionPairFixture.classifyFile(mathPath, base: base, head: head)
    }
}
