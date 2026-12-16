import ConsoleLib
import Foundation
import XCTest

/// The other test target has this class with the same test names (SW-26).
final class SameNames: XCTestCase {
    func testThrows() throws {
        _ = try ConsoleLib.failing()
    }

    func testExits() {
        print("exit in First")
        exit(3)
    }

    func testTraps() {
        ConsoleLib.trap("trap in First")
    }

    func testFails() {
        XCTFail("failure in First")
    }

    func testFailsInOne() {
        XCTAssertEqual("First", "First")
    }
}
