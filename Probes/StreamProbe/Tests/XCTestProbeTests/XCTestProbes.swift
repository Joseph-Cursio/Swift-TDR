import ProbeLib
import XCTest

/// XCTest result shapes under SwiftPM (SW-3).
final class XCTestProbes: XCTestCase {
    func testPasses() {
        XCTAssertEqual(ProbeLib.double(2), 4)
    }

    func testFails() {
        XCTAssertEqual(ProbeLib.double(2), 5)
    }

    func testThrows() throws {
        _ = try ProbeLib.failing()
    }

    func testSkips() throws {
        throw XCTSkip("probe skip")
    }

    func testExpectedFailure() {
        XCTExpectFailure("probe expected failure")
        XCTAssertEqual(ProbeLib.double(2), 5)
    }

    func testUnmatchedStrictExpectedFailure() {
        XCTExpectFailure("probe expected failure that does not happen", strict: true)
        XCTAssertEqual(ProbeLib.double(2), 4)
    }
}

/// A failing `setUpWithError` (NO-3).
final class XCTestSetupProbes: XCTestCase {
    override func setUpWithError() throws {
        throw ProbeLib.ProbeError()
    }

    func testAfterFailingSetUp() {
        XCTAssertTrue(true)
    }
}

/// More XCTest shapes found by review (SW-3, E9).
final class XCTestMoreProbes: XCTestCase {
    func testStrictWithoutReason() {
        let options = XCTExpectedFailure.Options()
        options.isStrict = true
        XCTExpectFailure(options: options)
        XCTAssertEqual(ProbeLib.double(2), 4)
    }

    func testMultiLineMessage() {
        XCTFail("first line\nsecond line")
    }

    func testObjectiveCException() {
        NSException(name: .invalidArgumentException, reason: "probe exception", userInfo: nil).raise()
    }

    final class Nested: XCTestCase {
        func testInNestedClass() {
            XCTFail("nested class failure")
        }
    }
}

private final class XCTestPrivateProbes: XCTestCase {
    func testInPrivateClass() {
        XCTFail("private class failure")
    }
}
