import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E106: the declarations a helper may not carry, and the places it may not sit or be named from.
@Suite("Assertion helpers: exclusions (E106)")
struct AssertionHelperExclusionTests {
    @Test("An overload or the same base name declared elsewhere in the target disqualifies")
    func sameNameElsewhere() {
        let overload = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                func check(_ value: String) { XCTAssertEqual(value, "1") }
                func testOne() { check(1) }
            }
            """)
        let elsewhere = FoldFixture.folds([
            "Tests/AppTests/A.swift": """
                import XCTest
                final class MathTests: XCTestCase {
                    func check(_ value: Int) { XCTAssertEqual(value, 1) }
                    func testOne() { check(1) }
                }
                """,
            "Tests/AppTests/B.swift": """
                struct Fixture { var check = 1 }
                """,
        ])
        let twins = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                #if os(macOS)
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                #else
                func check(_ value: Int) { XCTAssertEqual(value, 2) }
                #endif
                func testOne() { check(1) }
            }
            """)
        #expect(overload.isEmpty)
        #expect(elsewhere["AppTests.MathTests/testOne"]?.isEmpty == true)
        #expect(twins.isEmpty)
    }

    @Test("A recursive helper, or one no test calls, does not qualify")
    func recursionAndNoCallers() {
        let recursive = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertGreaterThan(value, 0); if value > 1 { check(value - 1) } }
                func testOne() { check(3) }
            }
            """)
        let uncalledSource = """
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                func testOne() { XCTAssertTrue(true) }
            }
            """
        let uncalled = FoldFixture.snapshot([FoldFixture.path: uncalledSource])
        #expect(recursive.isEmpty)
        #expect(uncalled.entries.allSatisfy { $0.fold == nil })
        #expect(uncalled.supportItems.contains { $0.names == ["check"] })
    }

    @Test(
        "override, @objc, dynamic and @IBAction helpers do not qualify",
        arguments: [
            "override func checkBlock", "@objc func checkBlock", "dynamic func checkBlock", "@IBAction func checkBlock",
        ]
    )
    func dispatchAttributes(declaration: String) {
        let source = """
            import XCTest
            final class MathTests: XCTestCase {
                \(declaration)(_ block: () -> Void) { XCTAssertTrue(true); block() }
                func testOne() { checkBlock {} }
            }
            """
        let plain = source.replacingOccurrences(of: declaration, with: "func checkBlock")
        #expect(FoldFixture.folded(source).isEmpty)
        #expect(FoldFixture.folded(plain) == ["MathTests.checkBlock"])
    }

    @Test("@MainActor, @available and @discardableResult do not stop a helper from qualifying")
    func allowedAttributes() {
        let allowed = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                @MainActor @available(macOS 13, *) @discardableResult
                func check(_ value: Int) -> Int { XCTAssertEqual(value, 1); return value }
                @MainActor func testOne() { check(1) }
            }
            """)
        #expect(allowed == ["MathTests.check"])
    }

    @Test("#selector(name) in a test disqualifies the helper")
    func selectorReference() {
        let folded = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                @objc func probe() {}
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                func testOne() { check(1); _ = #selector(check) }
            }
            """)
        #expect(folded.isEmpty)
    }

    @Test("A file-scope helper, a helper of a nested non-suite type and a property-check helper never qualify")
    func placementAndPropertyCheck() {
        let fileScope = FoldFixture.folded("""
            import Testing
            func expectOne(_ value: Int) { #expect(value == 1) }
            @Suite struct MathSuite {
                @Test func one() { expectOne(1) }
            }
            """)
        let nested = FoldFixture.folded("""
            import Testing
            @Suite struct MathSuite {
                enum Checks {
                    static func expectOne(_ value: Int) { #expect(value == 1) }
                }
                @Test func one() { Checks.expectOne(1) }
            }
            """)
        let property = FoldFixture.folded("""
            import Testing
            @Suite struct MathSuite {
                func expectLaw() async { await propertyCheck(input: Gen.int()) { value in #expect(value == value) } }
                @Test func law() async { await expectLaw() }
            }
            """)
        #expect(fileScope.isEmpty)
        #expect(nested.isEmpty)
        #expect(property.isEmpty)
    }

    @Test("An XCTest D6 candidate (zero parameters, not test-prefixed) does not qualify, nor a lifecycle method")
    func undiscoveredCandidate() {
        let folded = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func verifyState() { XCTAssertEqual(1, 1) }
                func testOne() { verifyState() }
            }
            """)
        let lifecycle = { (name: String) in
            FoldFixture.folded("""
                import Testing
                @Suite struct MathSuite {
                    func \(name)(_ value: Int) { #expect(value == 1) }
                    @Test func one() { \(name)(1) }
                }
                """)
        }
        #expect(folded.isEmpty)
        #expect(lifecycle("setUp").isEmpty)
        #expect(lifecycle("prepare") == ["MathSuite.prepare"])
    }

    @Test("A test that names the helper outside its body, in a trait, keeps it support")
    func traitReference() {
        let folded = FoldFixture.folded("""
            import Testing
            @Suite struct MathSuite {
                static func ready(_ value: Int) -> Bool { #expect(value == 1); return true }
                @Test(.enabled(if: ready(1))) func one() { _ = Self.ready(1) }
            }
            """)
        #expect(folded.isEmpty)
    }
}
