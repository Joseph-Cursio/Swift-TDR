import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E106: which suite helpers count as their callers' assertion helpers, one rule per test. The
/// source is read at both revisions, so these test the structural rule and the assertion condition.
@Suite("Assertion helpers: qualification (E106)")
struct AssertionHelperQualificationTests {
    // MARK: Qualifies

    @Test("An XCTest helper called only by its class's tests folds into each caller")
    func xctestHelper() {
        let folds = FoldFixture.folds("""
            import XCTest
            final class MathTests: XCTestCase {
                func checkDouble(_ value: Int) { XCTAssertEqual(value * 2, value + value) }
                func testOne() { checkDouble(1) }
                func testTwo() { checkDouble(2); checkDouble(3) }
                func testOther() { XCTAssertTrue(true) }
            }
            """)
        #expect(folds["AppTests.MathTests/testOne"] == ["MathTests.checkDouble"])
        #expect(folds["AppTests.MathTests/testTwo"] == ["MathTests.checkDouble"])
        #expect(folds["AppTests.MathTests/testOther"]?.isEmpty == true)
    }

    @Test("A helper in an extension of the suite in another file qualifies")
    func extensionInAnotherFile() {
        let folds = FoldFixture.folds([
            "Tests/AppTests/A.swift": """
                import XCTest
                final class MathTests: XCTestCase {
                    func testOne() { checkDouble(1) }
                }
                """,
            "Tests/AppTests/B.swift": """
                import XCTest
                extension MathTests {
                    func checkDouble(_ value: Int) { XCTAssertEqual(value * 2, value + value) }
                }
                """,
        ])
        #expect(folds["AppTests.MathTests/testOne"] == ["MathTests.checkDouble"])
    }

    @Test("A Swift Testing @Suite struct's helper qualifies, a zero-parameter one too")
    func swiftTestingSuite() {
        let folds = FoldFixture.folds("""
            import Testing
            @Suite struct MathSuite {
                func expectDouble(_ value: Int) { #expect(value * 2 == value + value) }
                func expectZero() { #expect(0 * 2 == 0) }
                @Test func one() { expectDouble(1); expectZero() }
            }
            """)
        #expect(folds["AppTests.MathSuite/one()"] == ["MathSuite.expectDouble", "MathSuite.expectZero"])
    }

    @Test("Static and generic helpers qualify, called bare or as self., Self. or Suite.")
    func staticGenericAndQualifiedCalls() {
        let folds = FoldFixture.folds("""
            import XCTest
            final class MathTests: XCTestCase {
                static func checkStatic(_ value: Int) { XCTAssertEqual(value, value) }
                func checkGeneric<T: Equatable>(_ value: T) { XCTAssertEqual(value, value) }
                func checkSelf(_ value: Int) { XCTAssertEqual(value, value) }
                func testStatic() { Self.checkStatic(1); MathTests.checkStatic(2) }
                func testGeneric() { checkGeneric(1); checkGeneric("a") }
                func testSelf() { self.checkSelf(1) }
            }
            """)
        #expect(folds["AppTests.MathTests/testStatic"] == ["MathTests.checkStatic"])
        #expect(folds["AppTests.MathTests/testGeneric"] == ["MathTests.checkGeneric"])
        #expect(folds["AppTests.MathTests/testSelf"] == ["MathTests.checkSelf"])
    }

    @Test("A static helper of a Swift Testing suite qualifies, called as Self. or Suite.")
    func staticSwiftTestingHelper() {
        let suite = FoldFixture.folds("""
            import Testing
            @Suite struct DiscountTests {
                static func expectRate(_ value: Int) { #expect(value < 100) }
                @Test func one() { Self.expectRate(10) }
                @Test func two() { DiscountTests.expectRate(20) }
            }
            """)
        #expect(suite["AppTests.DiscountTests/one()"] == ["DiscountTests.expectRate"])
        #expect(suite["AppTests.DiscountTests/two()"] == ["DiscountTests.expectRate"])
    }

    @Test("A nested suite's helper folds into the nested suite's tests")
    func nestedSuite() {
        let folds = FoldFixture.folds("""
            import Testing
            @Suite struct Outer {
                @Suite struct Inner {
                    func expectOne(_ value: Int) { #expect(value == 1) }
                    @Test func one() { expectOne(1) }
                }
            }
            """)
        #expect(folds["AppTests.Outer.Inner/one()"] == ["Outer.Inner.expectOne"])
    }

    // MARK: Does not qualify

    @Test("Opaque assertion-like calls alone, such as expectation(description:), do not qualify a helper")
    func opaqueOnly() {
        let folded = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func makeWaiter(_ name: String) -> XCTestExpectation { expectation(description: name) }
                func checkSnapshot(_ value: Int) { assertSnapshot(of: value) }
                func testOne() { _ = makeWaiter("a"); checkSnapshot(1) }
            }
            """)
        #expect(folded.isEmpty)
    }

    @Test("A setUp that calls the helper keeps it support")
    func setUpReferrer() {
        let folded = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                override func setUp() { check(1) }
                func testOne() { check(1) }
            }
            """)
        #expect(folded.isEmpty)
    }

    @Test("A helper called by another helper stays support; the calling helper still folds")
    func helperReferrer() throws {
        let source = """
            import XCTest
            final class MathTests: XCTestCase {
                func checkInner(_ value: Int) { XCTAssertEqual(value, 1) }
                func checkOuter(_ value: Int) { checkInner(value); XCTAssertNotEqual(value, 2) }
                func testOne() { checkOuter(1) }
            }
            """
        #expect(FoldFixture.folds(source)["AppTests.MathTests/testOne"] == ["MathTests.checkOuter"])
        let snapshot = FoldFixture.snapshot([FoldFixture.path: source])
        #expect(snapshot.supportItems.contains { $0.names == ["checkInner"] })
        #expect(!snapshot.supportItems.contains { $0.names == ["checkOuter"] })
        let entry = try #require(snapshot.entries.first)
        #expect(entry.contextMembers.contains { $0.hasSuffix("checkInner") })
    }

    @Test("A stored property's closure or a default argument that names the helper keeps it support")
    func storedClosureAndDefaultArgument() {
        let closure = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                lazy var run: () -> Void = { self.check(1) }
                func testOne() { check(1) }
            }
            """)
        let defaultArgument = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) -> Bool { XCTAssertEqual(value, 1); return true }
                func other(_ flag: Bool = check(1)) {}
                func testOne() { _ = check(1) }
            }
            """)
        #expect(closure.isEmpty)
        #expect(defaultArgument.isEmpty)
    }

    @Test("A test of a subclass or of another type that calls the helper keeps it support")
    func otherTypeCaller() {
        let subclass = FoldFixture.folded("""
            import XCTest
            class BaseTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                func testBase() { check(1) }
            }
            final class SubTests: BaseTests {
                func testSub() { check(1) }
            }
            """)
        let otherSuite = FoldFixture.folded("""
            import Testing
            @Suite struct First {
                static func expectOne(_ value: Int) { #expect(value == 1) }
                @Test func one() { Self.expectOne(1) }
            }
            @Suite struct Second {
                @Test func two() { First.expectOne(1) }
            }
            """)
        #expect(subclass.isEmpty)
        #expect(otherSuite.isEmpty)
    }

    @Test("An inherited XCTest identity folds like its declaring method")
    func inheritedIdentity() {
        let folds = FoldFixture.folds("""
            import XCTest
            class BaseTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                func testBase() { check(1) }
            }
            final class SubTests: BaseTests {}
            """)
        #expect(folds["AppTests.BaseTests/testBase"] == ["BaseTests.check"])
        #expect(folds["AppTests.SubTests/testBase"] == ["BaseTests.check"])
    }

    @Test("A member access on another base, an unapplied reference or a local of the same name disqualifies")
    func indirectReferences() {
        let member = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                func testOne() { check(1) }
                func testTwo() { parser.check(2) }
            }
            """)
        let unapplied = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                func testOne() { check(1) }
                func testTwo() { [1, 2].forEach(check) }
            }
            """)
        let local = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value, 1) }
                func testOne() { check(1) }
                func testTwo() {
                    func check(_ value: Int) { XCTAssertEqual(value, 2) }
                    check(2)
                }
            }
            """)
        #expect(member.isEmpty)
        #expect(unapplied.isEmpty)
        #expect(local.isEmpty)
    }
}
