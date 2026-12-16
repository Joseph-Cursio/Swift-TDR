import ConsoleLib
import Foundation
import XCTest

/// Writes to stderr, where macOS's XCTest writes too.
private func write(_ text: String) {
    FileHandle.standardError.write(Data(text.utf8))
}

/// Text without a line end, which XCTest's next line follows (SW-3, E113).
final class Unfinished: XCTestCase {
    func testBeforeTheIssue() {
        write("connecting... ")
        XCTFail("after text")
    }

    func testBeforeTheLastLine() {
        XCTFail("before text")
        write("closing... ")
    }

    func testAroundEveryLine() {
        write("one ")
        XCTFail("first")
        write("\n\ntwo ")
        XCTFail("second")
        write("three\nfour ")
    }

    func testNamesAFileFirst() {
        write("reading \(#filePath)")
        XCTFail("after a path")
    }

    func testThenThrows() throws {
        write("opening... ")
        _ = try ConsoleLib.failing()
    }

    func testThenExits() {
        write("leaving... ")
        exit(3)
    }

    func testThenTraps() {
        XCTFail("before text")
        write("falling... ")
        ConsoleLib.trap("after text")
    }
}

/// The same before a test's first line and after its last.
final class UnfinishedAroundTheTest: XCTestCase {
    override class func setUp() { write("class setUp... ") }
    override class func tearDown() { write("class tearDown... ") }
    override func setUp() { write("setUp... ") }
    override func tearDown() { write("tearDown... ") }

    func testFails() {
        XCTFail("between texts")
    }

    func testExits() {
        exit(3)
    }
}
