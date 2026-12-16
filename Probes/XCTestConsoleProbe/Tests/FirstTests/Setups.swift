import ConsoleLib
import XCTest

/// Failures in setup and teardown code (NO-3).
final class FailsInSetUp: XCTestCase {
    override func setUp() {
        XCTFail("in setUp")
    }

    func testAfterSetUp() {
        XCTAssertTrue(true)
    }
}

final class ThrowsInTearDown: XCTestCase {
    override func tearDownWithError() throws {
        throw ConsoleLib.LibError()
    }

    func testBeforeTearDown() {
        XCTAssertTrue(true)
    }
}

final class SkipsInSetUp: XCTestCase {
    override func setUpWithError() throws {
        throw XCTSkip("in setUp")
    }

    func testSkippedInSetUp() {
        XCTFail("not reached")
    }
}

/// Reported on macOS; on Linux the failure is lost (SW-26).
final class FailsInClassSetUp: XCTestCase {
    override class func setUp() {
        XCTFail("in class setUp")
    }

    func testAfterClassSetUp() {
        XCTAssertTrue(true)
    }
}
