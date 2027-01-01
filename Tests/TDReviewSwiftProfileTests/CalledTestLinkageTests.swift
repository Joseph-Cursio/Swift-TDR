import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E123, #40: what a test reaches by calling another test (WL-1).
@Suite("A test links what the tests it calls reach (WL-1, E45, E123)")
struct CalledTestLinkageTests {
    private static func linking(_ files: [String: String]) -> [String] { CalledTestFixture.linking(files) }

    private static func linking(_ source: String) -> [String] { CalledTestFixture.linking(["T": source]) }

    private static let inner = "@Test(arguments: [1]) func inner(_ value: Int) { #expect(alpha() == value) }"

    @Test("The issue's example: a test that calls a test links the change")
    func directCall() {
        #expect(Self.linking("\(Self.inner)\n@Test func outer() { inner(1) }") == ["inner(_:)", "outer()"])
    }

    @Test("A call is followed through other tests and through helpers, and a cycle ends")
    func transitive() {
        #expect(Self.linking("""
            \(Self.inner)
            func check() { inner(1) }
            @Test func one() { two() }
            @Test func two() { check(); one() }
            @Test func other() { #expect(Bool(true)) }
            """) == ["inner(_:)", "one()", "two()"])
    }

    @Test("In a suite: by the name alone, on self, on a value of the suite and in an extension's test", arguments: [
        "inner(1)", "self.inner(1)", "First().inner(1)", "try! First().inner(1)", "(try! First()).inner(1)",
        "[1].forEach { inner($0) }",
    ])
    func inSuite(call: String) {
        #expect(Self.linking([
            "T": "@Suite struct First {\n    \(Self.inner)\n}",
            "U": "extension First {\n    @Test func outer() { \(call) }\n}",
        ]) == ["First.inner(_:)", "First.outer()"])
    }

    @Test("In another suite: only on a value of the first", arguments: [
        ("First().inner(1)", true), ("Outer.First().inner(1)", true), ("inner(1)", false), ("self.inner(1)", false),
        ("Second().inner(1)", false), ("value.inner(1)", false), ("value.first.inner(1)", false),
    ])
    func otherSuite(call: String, links: Bool) {
        let found = Self.linking("""
            enum Outer {
                @Suite struct First {
                    \(Self.inner)
                }
                @Suite struct Second {
                    @Test func outer() { \(call) }
                }
            }
            """)
        #expect(found == ["Outer.First.inner(_:)"] + (links ? ["Outer.Second.outer()"] : []))
    }

    @Test("A name a test shares with something else is not a call of the test", arguments: [
        "#expect(Cart().inner == 3)", "#expect(Cart().inner(1) == 3)", "let inner = 3; #expect(inner == 3)",
        "func inner(_ value: Int) {}; inner(1)", "inner()", "inner(value: 1)", "inner(1, 2)", "let call = inner",
    ])
    func sharedName(body: String) {
        #expect(Self.linking("""
            struct Cart { var inner = 3; func inner(_ value: Int) -> Int { value } }
            \(Self.inner)
            @Test func outer() { \(body) }
            """) == ["inner(_:)"])
    }

    @Test("The suite's own function comes before a test at file scope")
    func shadowed() {
        #expect(Self.linking("""
            \(Self.inner)
            @Suite struct First {
                func inner(_ value: Int) {}
                @Test func outer() { inner(1) }
            }
            @Suite struct Second {
                @Test func outer() { inner(1) }
            }
            """) == ["Second.outer()", "inner(_:)"])
    }

    @Test("A private test in another file is not called")
    func privateInOtherFile() {
        let called = "@Test private func same() { #expect(alpha() == 1) }"
        let other = "@Test private func same() {}\n@Test func outer() { same() }"
        #expect(Self.linking(["T": called, "U": other]) == ["same()"])
        #expect(Self.linking(["T": called + "\n@Test func outer() { same() }"]) == ["outer()", "same()"])
    }

    @Test("What only the called test's attributes name is not reached: calling it doesn't evaluate them", arguments: [
        "@Test(arguments: [alpha()])\nfunc inner(_ value: Int) {}",
        "@Test(arguments: [alpha()]) func inner(_ value: Int) {}",
    ])
    func argumentsOfTheCalled(inner: String) {
        #expect(Self.linking("\(inner)\n@Test func outer() { inner(1) }") == ["inner(_:)"])
    }

    @Test("The body of a called test counts when its attributes are on the same line")
    func bodyBesideAttributes() {
        #expect(Self.linking("""
            @Test(arguments: [alpha()]) func inner(_ value: Int) { #expect(alpha() == value) }
            @Test func outer() { inner(1) }
            """) == ["inner(_:)", "outer()"])
    }

    @Test("XCTest: a call of an inherited test, of a superclass's version and of another class's test")
    func xctest() {
        #expect(Self.linking("""
            class BaseTests: XCTestCase {
                func testAlpha() { XCTAssertEqual(alpha(), 1) }
                func testBeta() { XCTAssertTrue(true) }
            }
            final class SubTests: BaseTests {
                override func testAlpha() { XCTAssertTrue(true) }
                override func testBeta() { super.testAlpha() }
                func testGamma() { testAlpha() }
                func testDelta() { BaseTests().testAlpha() }
            }
            """) == ["BaseTests.testAlpha", "SubTests.testBeta", "SubTests.testDelta"])
    }

    @Test("XCTest: an inherited test is found by its name, on self and on a value", arguments: [
        "testAlpha()", "self.testAlpha()", "SubTests().testAlpha()", "{ [weak self] in self?.testAlpha() }()",
        "self!.testAlpha()", "Self().testAlpha()", "SubTests.init().testAlpha()",
    ])
    func inherited(call: String) {
        let found = Self.linking("""
            class BaseTests: XCTestCase {
                func testAlpha() { XCTAssertEqual(alpha(), 1) }
            }
            final class SubTests: BaseTests {
                func testGamma() { \(call) }
            }
            """)
        #expect(found.contains("SubTests.testGamma"))
    }

    @Test("A call of an async test needs its await")
    func asynchronous() {
        let slow = "@Test func inner() async { #expect(alpha() == 1) }"
        #expect(Self.linking("\(slow)\n@Test func outer() async { await inner() }") == ["inner()", "outer()"])
        #expect(Self.linking("\(slow)\n@Test func outer() { inner() }") == ["inner()"])
    }
}
