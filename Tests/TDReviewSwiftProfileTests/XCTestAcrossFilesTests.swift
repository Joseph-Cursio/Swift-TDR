import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Findings 6 and 23: XCTest classes are found with a module-wide pass over the test target
/// (D21): superclass chains across files, `test*` methods in extensions, one identity per
/// subclass for inherited methods (SW-7), and the snapshot note for assumed classes.
@Suite("XCTest classes across files (D21, SW-7, SW-12)")
struct XCTestAcrossFilesTests {
    private func snapshot(_ files: [String: String]) -> InventorySnapshot {
        SwiftTestInventory.snapshot(of: files.map { SourceFile(path: $0.key, contents: $0.value) })
    }

    private func keys(_ snapshot: InventorySnapshot) -> [String] {
        snapshot.entries.map(\.key.description)
    }

    @Test("Finding 6: moving an XCTest method into a same-file extension keeps the test (Unchanged)")
    func sameFileExtensionMove() throws {
        let result = RevisionPairFixture.classifyFile(
            "Tests/AppTests/FooTests.swift",
            base: "final class FooTests: XCTestCase {\nfunc testA() { XCTAssertEqual(sut.value, 1) }\n}",
            head: """
            final class FooTests: XCTestCase {}
            extension FooTests {
            func testA() { XCTAssertEqual(sut.value, 1) }
            }
            """
        )
        let row = try RevisionPairFixture.row("AppTests.FooTests/testA", in: result)
        #expect(row.changeClass == .unchanged)
        #expect(row.match?.method == .key)
    }

    @Test("Finding 6: a typealiased XCTestCase superclass is followed")
    func typealiasedSuperclass() {
        let entries = BodyFixture.entries("typealias TC = XCTestCase\nfinal class FooTests: TC { func testA() {} }")
        #expect(entries.map(\.key.description) == ["LedgerTests.FooTests/testA"])
    }

    @Test("Finding 23: a subclass of a shared base class in another file is an XCTest class")
    func baseClassInAnotherFile() throws {
        let result = RevisionPairFixture.classify(
            base: [
                "Tests/LibTests/BaseCase.swift": "class BaseCase: XCTestCase {}",
                "Tests/LibTests/FooTests.swift": """
                final class FooTests: BaseCase { func testA() throws { XCTAssertEqual(f(1), 1) } }
                """,
                "Tests/LibTests/BarTests.swift": "final class BarTests: XCTestCase {}",
                "Tests/LibTests/BarTests+More.swift": "extension BarTests { func testB() { XCTAssertEqual(f(2), 2) } }",
            ],
            head: [
                "Tests/LibTests/BaseCase.swift": "class BaseCase: XCTestCase {}",
                "Tests/LibTests/FooTests.swift": """
                final class FooTests: BaseCase { func testA() throws { throw XCTSkip("later")
                XCTAssertEqual(f(1), 1) } }
                """,
                "Tests/LibTests/BarTests.swift": "final class BarTests: XCTestCase {}",
                "Tests/LibTests/BarTests+More.swift": "extension BarTests { func testB() { XCTAssertEqual(f(2), 3) } }",
            ]
        )
        #expect(result.rows.map(\.key.description) == ["LibTests.BarTests/testB", "LibTests.FooTests/testA"])
        let skipped = try RevisionPairFixture.row("LibTests.FooTests/testA", in: result)
        #expect(skipped.changeClass == .silenced)
        let changed = try RevisionPairFixture.row("LibTests.BarTests/testB", in: result)
        #expect(changed.changeClass == .modifiedAssertive)
        #expect(changed.direction == .changed)
    }

    @Test("SW-7: inherited test* methods give one identity per subclass, with the ancestor's body")
    func inheritedIdentities() throws {
        let result = snapshot([
            "Tests/LibTests/BaseCase.swift": """
            class BaseCase: XCTestCase {
                func testShared() { XCTAssertEqual(f(1), 1) }
                func testOverridden() { XCTAssertEqual(f(2), 2) }
            }
            """,
            "Tests/LibTests/Sub.swift": """
            class MidTests: BaseCase {
                override func testOverridden() { XCTAssertEqual(f(2), 3) }
            }
            final class LeafTests: MidTests {}
            """,
        ])
        #expect(keys(result) == [
            "LibTests.BaseCase/testOverridden",
            "LibTests.BaseCase/testShared",
            "LibTests.LeafTests/testOverridden",
            "LibTests.LeafTests/testShared",
            "LibTests.MidTests/testOverridden",
            "LibTests.MidTests/testShared",
        ])
        let byKey = Dictionary(uniqueKeysWithValues: result.entries.map { ($0.key.description, $0) })
        let base = try #require(byKey["LibTests.BaseCase/testShared"])
        let leaf = try #require(byKey["LibTests.LeafTests/testShared"])
        #expect(leaf.bodyHash == base.bodyHash)
        #expect(leaf.file == "Tests/LibTests/BaseCase.swift")
        // A subclass overriding a method uses its own body, and so does the leaf below it.
        let mid = try #require(byKey["LibTests.MidTests/testOverridden"])
        let leafOverridden = try #require(byKey["LibTests.LeafTests/testOverridden"])
        #expect(mid.bodyHash != byKey["LibTests.BaseCase/testOverridden"]?.bodyHash)
        #expect(leafOverridden.bodyHash == mid.bodyHash)
        #expect(leafOverridden.file == "Tests/LibTests/Sub.swift")
    }

    @Test("D21: a superclass outside the target is assumed XCTestCase when test* methods exist; noted")
    func assumedSuperclass() {
        let result = snapshot([
            "Tests/LibTests/A.swift": """
            final class ATests: MuterTestCase { func testA() {} func helper() {} }
            final class Helper: SomeBase { func run() {} }
            final class Conforming: Sendable { func testNotATest() {} }
            """,
            "Tests/LibTests/B.swift": "final class BTests: ATests {}",
        ])
        #expect(keys(result) == ["LibTests.ATests/testA", "LibTests.BTests/testA"])
        #expect(result.undiscovered.map(\.key.description) == ["LibTests.ATests/helper"])
        #expect(result.notes == ["assumed XCTestCase subclasses (superclass outside the target): 2 classes (D21)"])
        let direct = snapshot(["Tests/LibTests/A.swift": "final class ATests: XCTestCase { func testA() {} }"])
        #expect(direct.notes.isEmpty)
    }

    @Test("D21: a subclass without its own tests under an assumed base with tests inherits them")
    func assumedBaseWithTests() {
        let result = snapshot([
            "Tests/LibTests/A.swift": "class Base: External {}\nfinal class Leaf: Base { func testLeaf() {} }",
        ])
        #expect(keys(result) == ["LibTests.Leaf/testLeaf"])
        #expect(result.notes == ["assumed XCTestCase subclasses (superclass outside the target): 1 class (D21)"])
    }

    @Test("Finding 23: test* methods in an extension in another file are tests; candidates follow")
    func extensionInAnotherFile() {
        let result = snapshot([
            "Tests/LibTests/BarTests.swift": "final class BarTests: XCTestCase {}",
            "Tests/LibTests/BarTests+More.swift": "extension BarTests { func testB() {} func xtestC() {} }",
        ])
        #expect(keys(result) == ["LibTests.BarTests/testB"])
        #expect(result.undiscovered.map(\.key.description) == ["LibTests.BarTests/xtestC"])
    }

    @Test("Classes in different test targets do not see each other")
    func separateModules() {
        let result = snapshot([
            "Tests/ATests/Base.swift": "class BaseCase: XCTestCase {}",
            "Tests/BTests/Foo.swift": "final class FooTests: BaseCase {}\nextension FooTests { func helper() {} }",
        ])
        #expect(result.entries.isEmpty)
        #expect(result.notes.isEmpty)
    }
}
