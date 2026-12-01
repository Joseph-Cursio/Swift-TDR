import ProbeLib
import XCTest

/// An XCTest trap under `--parallel`, where SwiftPM runs each test in its own process (SW-3).
final class XCTestCrashProbes: XCTestCase {
    func testTraps() {
        ProbeLib.trap()
    }

    func testBystander() {
        XCTAssertEqual(ProbeLib.double(1), 2)
    }
}

/// A test whose process exits with a status, not a signal: SwiftPM prints no signal line.
final class XCTestExitProbes: XCTestCase {
    func testExits() {
        print("before blank")
        print("")
        print("after blank")
        exit(3)
    }
}
