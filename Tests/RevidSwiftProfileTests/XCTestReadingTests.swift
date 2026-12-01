import Foundation
import RevidCore
@testable import RevidSwiftProfile
import Testing

/// SW-3, E9: XCTest console lines and xUnit edge cases.
@Suite("XCTest under SwiftPM: console lines and xUnit edge cases (SW-3)")
struct XCTestReadingTests {
    @Test("An issue line gives the test, location and message")
    func issueLine() {
        let line = "/w/Tests/T/A.swift:11: error: -[T.A testFails] : "
            + "XCTAssertEqual failed: (\"4\") is not equal to (\"5\")"
        #expect(XCTestConsoleLine.parse(Substring(line)) == .issue(
            runnerID: "T.A/testFails", path: "/w/Tests/T/A.swift", line: 11,
            message: "XCTAssertEqual failed: (\"4\") is not equal to (\"5\")"
        ))
    }

    @Test("A crash line names the test its process ran")
    func crashLine() {
        let line = "error: Process '/X/xctest -XCTest T.A/testTraps /p/T.xctest' exited with unexpected signal code 5"
        #expect(XCTestConsoleLine.parse(Substring(line)) == .crash(runnerID: "T.A/testTraps", line: line))
    }

    @Test("A Swift Testing helper crash names no XCTest test, and other lines are ignored", arguments: [
        "error: Process '/X/swiftpm-testing-helper --test-bundle-path /p/T' exited with unexpected signal code 5",
        "<unknown>:0: -[T.A testX] : Test skipped: threw error \"E\"",
        "XCTExpectFailure: ignoring unmatched expected failure issue",
    ])
    func ignoredLines(line: String) {
        #expect(XCTestConsoleLine.parse(Substring(line)) == nil)
    }

    @Test("Test Suite lines end a test's block; the Executed summary gives the unexpected count")
    func structuralLines() {
        #expect(XCTestConsoleLine.parse("Test Suite 'Selected tests' started at 2026-11-30 19:47:30.177.") == .suite)
        #expect(XCTestConsoleLine.parse("\t Executed 1 test, with 1 failure (1 unexpected) in 0.089 (0.089) seconds")
            == .executed(unexpected: 1))
        let finished = XCTestConsoleLine.parse("Test Case '-[T.A testX]' failed (0.089 seconds).")
        #expect(finished == .finished(runnerID: "T.A/testX"))
    }

    @Test("A failure the console does not explain reads FAIL(outside) with xUnit's message")
    func unexplainedFailure() throws {
        let xunit = #"<testsuites><testsuite><testcase classname="T.A" name="testX">"#
            + #"<failure message="failure"></failure></testcase></testsuite></testsuites>"#
        let reading = try XCTestResultReader(packageRoot: "/w", locator: nil).read(xunit: Data(xunit.utf8), console: "")
        #expect(reading.tests.first?.outcome == .fail(site: .outside))
        #expect(reading.tests.first?.cell?.issues.map(\.message) == ["failure"])
        #expect(!reading.capabilities.assertionSite)
    }

    @Test("Malformed xUnit is an error; console issues for unlisted tests are warned about")
    func malformedAndUnlisted() throws {
        let reader = XCTestResultReader(packageRoot: nil, locator: nil)
        #expect(throws: XUnitFormatError.self) {
            try reader.read(xunit: Data("<testsuites>".utf8), console: "")
        }
        let empty = Data("<testsuites></testsuites>".utf8)
        let reading = try reader.read(xunit: empty, console: "/w/A.swift:3: error: -[T.A testGone] : boom")
        #expect(reading.warnings == ["console reports T.A/testGone, which the xUnit file does not list"])
    }
}
