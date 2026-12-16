import Foundation
import XCTest

/// Tests that print what XCTest prints, as tests of a log parser do (SW-3).
final class Lookalikes: XCTestCase {
    func testPrintsAnotherTest() {
        print("Test Suite 'Shapes' started at 2026-01-01 00:00:00.000")
        print("Test Case 'Shapes.testUnwrap' started at 2026-01-01 00:00:00.000")
        print("/x/Y.swift:3: error: Shapes.testUnwrap : printed, not recorded")
        print("Test Case 'Shapes.testUnwrap' failed (0.1 seconds)")
        print("\t Executed 1 test, with 1 failure (1 unexpected) in 0.1 (0.1) seconds")
        XCTFail("the real failure")
    }

    func testPrintsAnIssueWithAPath() {
        print("/x/Y.swift:3: error: Other.testX : printed, not recorded")
        print("note.swift:4: error: cannot find 'x' in scope")
        XCTFail("after printed lines")
    }
}
