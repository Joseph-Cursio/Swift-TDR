import ConsoleLib
import Foundation
import XCTest

/// Failure shapes of XCTest itself (SW-3, E9).
final class Shapes: XCTestCase {
    func testUnwrap() throws {
        let missing: Int? = nil
        _ = try XCTUnwrap(missing)
    }

    func testAssertionThrows() {
        XCTAssertEqual(try ConsoleLib.failing(), 1)
    }

    func testTimeout() {
        wait(for: [expectation(description: "never")], timeout: 0.05)
    }

    func testTimeoutThenThrows() throws {
        wait(for: [expectation(description: "never")], timeout: 0.05)
        _ = try ConsoleLib.failing()
    }

    func testAssertionThenThrows() throws {
        XCTAssertTrue(false, "first")
        _ = try ConsoleLib.failing()
    }

    func testTwoFailures() {
        XCTAssertTrue(false, "one")
        XCTAssertNil(2, "two")
    }

    func testAsyncThrows() async throws {
        await Task.yield()
        _ = try ConsoleLib.failing()
    }

    func testAsyncFails() async {
        await Task.yield()
        XCTFail("async failure")
    }

    @MainActor func testMainActorFails() {
        XCTFail("main actor failure")
    }

    func testFailsWithoutMessage() {
        XCTFail()
    }

    func testMessageLooksLikeAnIssue() {
        XCTFail("a : b\n/x/Y.swift:3: error: Shapes.testOther : not this test")
    }

    func testInHelper() {
        helperFails()
    }

    private func helperFails() {
        XCTFail("in a helper")
    }

    func testSkipsThenNothing() throws {
        throw XCTSkip("skipped")
    }

    func testExitsWithZero() {
        exit(0)
    }
}

extension Shapes {
    func testInAnExtension() {
        XCTFail("in an extension")
    }
}

class Base: XCTestCase {
    func testInherited() {
        XCTFail("inherited, in \(type(of: self))")
    }
}

final class Derived: Base {}
