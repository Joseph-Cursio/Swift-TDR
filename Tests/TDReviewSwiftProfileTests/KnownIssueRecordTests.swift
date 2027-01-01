import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

private typealias Stream = SyntheticStream

/// E127: a red or XFAIL cell keeps what the run said about the test's known issues, by their places in test files.
@Suite("Swift Testing stream → the known issues of a cell")
struct KnownIssueRecordTests {
    private static let testID = Stream.id("t()", line: 10)
    private static let known = Stream.issue(
        testID, failure: false, at: Stream.location(line: 11, column: 9), known: true
    )
    private static let notRecorded = Stream.issue(
        testID, failure: true, at: Stream.location(line: 13, column: 9), message: "Known issue was not recorded"
    )
    private static let failure = Stream.issue(
        testID, failure: true, at: Stream.location(line: 12, column: 9), message: "Expectation failed: x"
    )

    private static func cell(_ issues: [String], locator: FailureSiteLocator? = nil) throws -> CellResult {
        let lines = Stream.process(
            records: [Stream.suite(), Stream.function("t()", line: 10)],
            events: [Stream.event("testStarted", testID)] + issues + [Stream.event("testEnded", testID)],
            died: false
        )
        let reader = try SwiftTestingStreamReader(version: "6.4", packageRoot: Stream.root, locator: locator)
        return try #require(reader.read(Stream.data(lines)).tests.first?.cell)
    }

    @Test("The known issues that happened, by place, and whether one didn't")
    func redCells() throws {
        #expect(try Self.cell([Self.failure]).knownIssues == nil)
        #expect(try Self.cell([Self.known, Self.failure]).knownIssues
            == KnownIssueRecord(happened: [Self.place(Stream.file)]))
        #expect(try Self.cell([Self.notRecorded, Self.failure]).knownIssues
            == KnownIssueRecord(happened: [], notRecorded: true))
    }

    @Test("The evidence stays the failure's, and an XFAIL cell's is its known issues")
    func evidence() throws {
        #expect(try Self.cell([Self.known, Self.failure]).issues.map(\.message) == ["Expectation failed: x"])
        let expected = try Self.cell([Self.known])
        #expect(expected.outcome == .xfail)
        #expect(expected.knownIssues == KnownIssueRecord(happened: [Self.place(Stream.file)]))
        #expect(expected.issues.map(\.location?.line) == [11])
    }

    @Test("Any file of a test target counts; a line of production code, which can move, doesn't")
    func files() throws {
        let helper = "Tests/LibTests/Helpers.swift"
        let locator = FailureSiteLocator(
            entries: [], setupSpans: [:], fileIDs: FileIDIndex(testFiles: [Stream.file: "LibTests", helper: "LibTests"])
        )
        let issues = [Stream.file, helper, "Sources/Lib/Check.swift"].map { file in
            Stream.issue(
                Self.testID, failure: false, at: Stream.location(line: 11, column: 9, file: file), known: true
            )
        }
        let expected = KnownIssueRecord(happened: [Self.place(helper), Self.place(Stream.file)])
        let result = try Self.cell(issues, locator: locator)
        #expect(result.outcome == .xfail)
        #expect(result.issues.count == 3)
        #expect(result.knownIssues == expected)
        #expect(try Self.cell(issues + [Self.failure], locator: locator).knownIssues == expected)
    }

    private static func place(_ path: String) -> IssueLocation {
        IssueLocation(path: path, line: 11, column: 9)
    }
}
