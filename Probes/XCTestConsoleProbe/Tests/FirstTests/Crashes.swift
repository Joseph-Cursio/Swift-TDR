import ConsoleLib
import Foundation
import XCTest

/// Processes that die, in other ways than StreamProbe's (SW-3, NO-2, WL-1).
final class Crashes: XCTestCase {
    func testTrapsOnAnotherThread() async {
        await Task.detached { ConsoleLib.trap("trap in a task") }.value
    }

    func testDeepTrap() {
        XCTAssertEqual(ConsoleLib.trap(atDepth: 40), 0)
    }

    func testAborts() {
        abort()
    }

    func testKilled() {
        kill(getpid(), SIGKILL)
    }

    func testFailsThenTraps() {
        XCTFail("before the trap")
        ConsoleLib.trap("after a failure")
    }
}
