import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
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
        let reading = try XCTestResultReader(packageRoot: "/w", locator: nil, dialect: .darwin)
            .read(xunit: Data(xunit.utf8), console: "")
        #expect(reading.tests.first?.outcome == .fail(site: .outside))
        #expect(reading.tests.first?.cell?.issues.map(\.message) == ["failure"])
        #expect(!reading.capabilities.assertionSite)
    }

    /// `T.A/testX` declared at lines 10–14 of `Tests/T/A.swift`, with setup code at lines 3–5.
    private static let locator = FailureSiteLocator(
        entries: [
            InventoryEntry(
                key: TestKey(module: "T", suitePath: ["A"], name: "testX"), file: "Tests/T/A.swift",
                span: LineSpan(start: 10, end: 14), framework: "xctest", bodyHash: "h"
            ),
        ],
        setupSpans: ["Tests/T/A.swift": [LineSpan(start: 3, end: 5)]]
    )

    /// The outcome of `T.A/testX` failing in xUnit, with `issues` (line, message) on the console.
    private func outcome(_ issues: [(Int, String)], unexpected: Int) throws -> Outcome? {
        let xunit = #"<testsuites><testsuite><testcase classname="T.A" name="testX">"#
            + #"<failure message="failure"></failure></testcase></testsuite></testsuites>"#
        let console = issues.map { "/w/Tests/T/A.swift:\($0.0): error: -[T.A testX] : \($0.1)" } + [
            "Test Case '-[T.A testX]' failed (0.089 seconds).",
            "\t Executed 1 test, with \(issues.count) failures (\(unexpected) unexpected) in 0.089 (0.089) seconds",
        ]
        let reader = XCTestResultReader(packageRoot: "/w", locator: Self.locator, dialect: .darwin)
        return try reader.read(xunit: Data(xunit.utf8), console: console.joined(separator: "\n")).tests.first?.outcome
    }

    @Test("NO-2, E9: an unexplained failure is located at the test's declaration with xUnit's message")
    func unexplainedFailureLocated() throws {
        let xunit = #"<testsuites><testsuite><testcase classname="T.A" name="testX">"#
            + #"<failure message="failure"></failure></testcase></testsuite></testsuites>"#
        let reading = try XCTestResultReader(packageRoot: "/w", locator: Self.locator, dialect: .darwin)
            .read(xunit: Data(xunit.utf8), console: "")
        let cell = try #require(reading.tests.first?.cell)
        #expect(cell.outcome == .fail(site: .outside))
        let issue = try #require(cell.issues.first)
        #expect(issue.location == IssueLocation(path: "Tests/T/A.swift", line: 10))
        #expect(issue.message == "failure")
        #expect(issue.site == .outside)
        #expect(issue.details == [XCTestResultReader.declarationDetail])
        #expect(DenyList.violations(in: XCTestResultReader.declarationDetail).isEmpty)
    }

    @Test("NO-2: an xUnit failure with an empty message still carries one")
    func unexplainedFailureWithoutMessage() throws {
        let xunit = #"<testsuites><testsuite><testcase classname="T.A" name="testX">"#
            + #"<failure></failure></testcase></testsuite></testsuites>"#
        let reading = try XCTestResultReader(packageRoot: "/w", locator: Self.locator, dialect: .darwin)
            .read(xunit: Data(xunit.utf8), console: "")
        let issue = try #require(reading.tests.first?.cell?.issues.first)
        #expect(issue.message == XCTestResultReader.unexplainedMessage)
        #expect(DenyList.violations(in: XCTestResultReader.unexplainedMessage).isEmpty)
    }

    @Test("NO-2: the locator finds a declaration without a file only when one file declares the key")
    func declarationWithoutFile() {
        let key = TestKey(module: "T", suitePath: ["A"], name: "testX")
        #expect(Self.locator.declaration(of: key, file: nil) == IssueLocation(path: "Tests/T/A.swift", line: 10))
        #expect(Self.locator.declaration(of: key, file: "Tests/T/B.swift") == nil)
        let twice = FailureSiteLocator(
            entries: ["Tests/T/A.swift", "Tests/T/B.swift"].map { file in
                InventoryEntry(
                    key: key, file: file, span: LineSpan(start: 3, end: 4), framework: "xctest", bodyHash: "h"
                )
            },
            setupSpans: [:]
        )
        #expect(twice.declaration(of: key, file: nil) == nil)
        var tied = key
        tied.tieBreakerFile = "Tests/T/B.swift"
        #expect(twice.declaration(of: tied, file: nil) == IssueLocation(path: "Tests/T/B.swift", line: 3))
    }

    @Test("E43: an assertion issue alone reads FAIL@A; beside a setup issue the row reads FAIL(setup)")
    func setupOverAssertion() throws {
        let assertion = (12, "XCTAssertEqual failed: (\"1\") is not equal to (\"2\")")
        let setup = (4, "XCTAssertTrue failed")
        #expect(try outcome([assertion], unexpected: 0) == .fail(site: .assertion))
        #expect(try outcome([assertion, setup], unexpected: 0) == .fail(site: .setup))
        #expect(try outcome([setup, assertion], unexpected: 0) == .fail(site: .setup))
    }

    @Test("E43: a setup issue beside a thrown error reads FAIL(setup), not ERROR")
    func setupOverThrown() throws {
        let thrown = (12, "failed: caught error: \"E\"")
        #expect(try outcome([thrown], unexpected: 1) == .error)
        #expect(try outcome([thrown, (4, "XCTAssertTrue failed")], unexpected: 1) == .fail(site: .setup))
    }

    @Test("Malformed xUnit is an error; console issues for unlisted tests are warned about")
    func malformedAndUnlisted() throws {
        let reader = XCTestResultReader(packageRoot: nil, locator: nil, dialect: .darwin)
        #expect(throws: XUnitFormatError.self) {
            try reader.read(xunit: Data("<testsuites>".utf8), console: "")
        }
        let empty = Data("<testsuites></testsuites>".utf8)
        let reading = try reader.read(xunit: empty, console: "/w/A.swift:3: error: -[T.A testGone] : boom")
        #expect(reading.warnings == ["console reports T.A/testGone, which the xUnit file does not list"])
    }

    @Test("macOS's <unknown>:0 keeps its place; only Linux's line 0 means nowhere (E112)")
    func unknownLocationOnDarwin() throws {
        let xml = #"<testcase classname="T.A" name="testX"><failure message="failure"></failure></testcase>"#
        let console = "<unknown>:0: error: -[T.A testX] : failed - x\n"
        let reading = try XCTestResultReader(packageRoot: "/w", locator: Self.locator, dialect: .darwin)
            .read(xunit: Data("<testsuites><testsuite>\(xml)</testsuite></testsuites>".utf8), console: console)
        #expect(reading.tests.first?.cell?.issues.map(\.location) == [IssueLocation(path: "<unknown>", line: 0)])
        #expect(reading.tests.first?.cell?.issues.first?.details.isEmpty == true)
    }
}
