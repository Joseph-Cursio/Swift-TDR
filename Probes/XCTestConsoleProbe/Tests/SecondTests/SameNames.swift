import ConsoleLib
import Foundation
import XCTest

/// The other test target has this class with the same test names (SW-26).
final class SameNames: XCTestCase {
    func testThrows() throws {
        _ = try ConsoleLib.failing()
    }

    func testExits() {
        print("exit in Second")
        exit(3)
    }

    func testTraps() {
        ConsoleLib.trap("trap in Second")
    }

    func testFails() {
        XCTFail("failure in Second")
    }

    func testFailsInOne() {
        XCTAssertEqual("Second", "First")
    }
}
