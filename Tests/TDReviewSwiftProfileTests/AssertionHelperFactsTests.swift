import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E106: a folded helper's facts read as the same code inlined would: its own early exits count,
/// its declaration adds no condition depth, a caller's local function cannot capture its names, and
/// only calls whose arguments bind to its parameters are calls of it.
@Suite("Assertion helpers: facts as inlined (E106)")
struct AssertionHelperFactsTests {
    private static func row(_ name: String, _ base: String, _ head: String) throws -> ClassifiedRow {
        try RevisionPairFixture.row("AppTests.MathTests/\(name)", in: FoldFixture.classifyMath(base, head))
    }

    private static func suite(one: String) -> String {
        """
        import Testing
        @Suite struct MathTests {
            func roundTrip(_ value: Int) { #expect(value * 2 == 4) }
            @Test func one() { \(one) }
            @Test func two() { roundTrip(2) }
        }
        """
    }

    @Test("An early return added inside the helper, before its assertion, is a new early exit: looser")
    func helperEarlyReturn() throws {
        let row = try Self.row(
            "testOne", FoldFixture.mathTests(),
            FoldFixture.mathTests("func check(_ value: Int) { if isDone() { return }; XCTAssertEqual(value * 2, 4) }")
        )
        #expect(row.flags.contains(.foldedHelper))
        #expect(row.changeClass == .modifiedAssertive, "\(row.changeClass) \(row.reasons)")
        #expect(row.direction == .looser)
        #expect(row.reasons.contains("new early return"))
    }

    @Test("A return after the helper's last assertion, or inside a closure in it, is no early exit")
    func helperLateReturn() throws {
        let late = try Self.row(
            "testOne", FoldFixture.mathTests(),
            FoldFixture.mathTests("func check(_ value: Int) { XCTAssertEqual(value * 2, 4); if isDone() { return } }")
        )
        let closure = try Self.row(
            "testOne", FoldFixture.mathTests(),
            FoldFixture.mathTests(
                "func check(_ value: Int) { _ = { () -> Bool in return isDone() }; XCTAssertEqual(value * 2, 4) }"
            )
        )
        #expect(late.changeClass == .modifiedStructural, "\(late.changeClass) \(late.reasons)")
        #expect(closure.changeClass == .modifiedStructural, "\(closure.changeClass) \(closure.reasons)")
    }

    @Test("Extracting an assertion into an agreed helper is not 'now conditional'; folding adds no depth")
    func extractedIntoHelper() throws {
        let base = Self.suite(one: "let value = 2; #expect(value * 2 == 4)")
        let extracted = try Self.row("one()", base, Self.suite(one: "roundTrip(2)"))
        #expect(extracted.flags.contains(.foldedHelper))
        #expect(!extracted.reasons.contains("assertion now conditional"), "\(extracted.reasons)")
        #expect(extracted.direction != .looser)
        let snapshot = FoldFixture.snapshot([FoldFixture.mathPath: Self.suite(one: "roundTrip(2)")])
        let one = try #require(snapshot.entries.first { $0.key.name == "one()" })
        #expect(one.comparedBody.assertions.map(\.conditionDepth) == [0])
    }

    @Test("A conditional assertion replaced by an unconditional helper call is stricter")
    func conditionalToHelper() throws {
        let base = Self.suite(one: "if Bool.random() { #expect(2 * 2 == 4) }")
        let row = try Self.row("one()", base, Self.suite(one: "roundTrip(2)"))
        #expect(row.flags.contains(.foldedHelper))
        #expect(row.direction == .stricter, "\(row.changeClass) \(row.reasons)")
    }

    @Test("A caller declaring a local function with a name the helper uses keeps the helper support")
    func callerLocalFunction() {
        let source = { (local: String) in
            """
            import XCTest
            final class MathTests: XCTestCase {
                func limit() -> Int { 10 }
                func check(_ value: Int) { XCTAssertLessThan(value, limit()) }
                func testOne() { func \(local)() -> Int { 3 }; check(2); XCTAssertEqual(\(local)(), 3) }
            }
            """
        }
        #expect(FoldFixture.folded(source("limit")).isEmpty)
        #expect(FoldFixture.folded(source("cap")) == ["MathTests.check"])
    }

    @Test("A helper named like an inherited XCTestCase method, overloading it by type alone, never qualifies")
    func inheritedByType() {
        let folded = FoldFixture.folded("""
            import XCTest
            final class WaitTests: XCTestCase {
                func wait(for condition: @autoclosure () -> Bool, timeout: Double = 1) { XCTAssertTrue(condition()) }
                func measure(_ iterations: Int) { XCTAssertEqual(iterations, 3) }
                func testPolls() { wait(for: true); measure(3) }
                func testInherited() {
                    let done = expectation(description: "d"); done.fulfill(); wait(for: [done], timeout: 1)
                    measure { _ = 1 + 1 }
                }
            }
            """)
        #expect(folded.isEmpty)
    }

    @Test("A closure binds only to a function-typed parameter; a trailing closure skips a defaulted one (SE-0286)")
    func closureBinding() {
        let folds = FoldFixture.folds("""
            import XCTest
            final class MathTests: XCTestCase {
                func repeatCheck(_ times: Int) { XCTAssertEqual(times, 3) }
                func withFixture(_ setup: (() -> Void)? = nil, _ body: () throws -> Void) {
                    setup?(); XCTAssertNoThrow(try body())
                }
                func testOne() { repeatCheck(3) }
                func testTwo() { repeatCheck { } }
                func testThree() { withFixture { _ = 1 } }
                func testFour() { withFixture({ }) { _ = 1 } }
            }
            """)
        // testTwo's closure cannot bind to `times: Int`, so repeatCheck stays support for testOne too.
        #expect(folds["AppTests.MathTests/testOne"]?.isEmpty == true)
        #expect(folds["AppTests.MathTests/testThree"] == ["MathTests.withFixture"])
        #expect(folds["AppTests.MathTests/testFour"] == ["MathTests.withFixture"])
    }

    @Test("A local function nested deeper than the caller's own statements does not capture: the helper folds")
    func nestedLocalFunction() {
        let folded = FoldFixture.folded("""
            import XCTest
            final class MathTests: XCTestCase {
                func limit() -> Int { 10 }
                func check(_ value: Int) { XCTAssertLessThan(value, limit()) }
                func testOne() { _ = { () -> Int in func limit() -> Int { 3 }; return limit() }(); check(2) }
            }
            """)
        #expect(folded == ["MathTests.check"])
    }

    @Test("A call of an inherited method sharing the helper's base name keeps the helper support")
    func inheritedSameName() {
        let folded = FoldFixture.folded("""
            import XCTest
            final class AsyncTests: XCTestCase {
                func wait(until condition: () -> Bool) { XCTAssertTrue(condition()) }
                func testUsesXCTestWait() {
                    let done = expectation(description: "d"); done.fulfill(); wait(for: [done], timeout: 1)
                }
                func testUsesHelper() { wait(until: { true }) }
            }
            """)
        #expect(folded.isEmpty)
    }

    @Test("Calls that bind through defaults, variadics and trailing closures are direct calls")
    func labelBinding() {
        let folds = FoldFixture.folds("""
            import XCTest
            final class MathTests: XCTestCase {
                func check(
                    _ values: Int..., within limit: Int = 10, _ make: () -> Int = { 0 }, then done: () -> Void = {}
                ) {
                    XCTAssertTrue(values.allSatisfy { $0 < limit + make() }); done()
                }
                func testOne() { check(1, 2, 3) }
                func testTwo() { check(1, within: 3) }
                func testThree() { check(1) { 2 } }
                func testFour() { check(1, within: 3) { 2 } then: {} }
                func testFive() { check() }
            }
            """)
        for name in ["testOne", "testTwo", "testThree", "testFour", "testFive"] {
            #expect(folds["AppTests.MathTests/\(name)"] == ["MathTests.check"], "\(name)")
        }
    }

    @Test("A call with a label the helper does not take, or one argument too many, keeps the helper support")
    func labelMismatch() {
        let source = { (call: String) in
            """
            import XCTest
            final class MathTests: XCTestCase {
                func check(_ value: Int) { XCTAssertEqual(value * 2, 4) }
                func testOne() { check(2) }
                func testTwo() { \(call) }
            }
            """
        }
        #expect(FoldFixture.folded(source("check(value: 2)")).isEmpty)
        #expect(FoldFixture.folded(source("check(2, 3)")).isEmpty)
        #expect(FoldFixture.folded(source("check(2) { }")).isEmpty)
        #expect(FoldFixture.folded(source("check(2)")) == ["MathTests.check"])
    }
}
