import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Findings 8 and 25: body markers are counted per occurrence (D4), so a second marker of a
/// kind the test already has is a newly added marker and the row reads Silenced.
@Suite("Silence markers per occurrence (D4, SW-15, CL-5)")
struct SilenceMarkerOccurrenceTests {
    private static let path = "Tests/AppTests/T.swift"

    @Test("Finding 8: wrapping a second assertion in withKnownIssue is Silenced")
    func secondKnownIssue() throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: "struct S { @Test func t() { withKnownIssue { #expect(a == 1) }\n#expect(b == 2) } }",
            head: """
            struct S { @Test func t() { withKnownIssue { #expect(a == 1) }
            withKnownIssue { #expect(b == 2) } } }
            """
        )
        let row = try RevisionPairFixture.row("AppTests.S/t()", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["with-known-issue"])
    }

    @Test("Finding 8: a second XCTSkipIf is Silenced")
    func secondSkipIf() throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: """
            final class ATests: XCTestCase { func testA() throws { try XCTSkipIf(isCI)
            XCTAssertEqual(a, 1) } }
            """,
            head: """
            final class ATests: XCTestCase { func testA() throws { try XCTSkipIf(isCI)
            try XCTSkipIf(true)
            XCTAssertEqual(a, 1) } }
            """
        )
        let row = try RevisionPairFixture.row("AppTests.ATests/testA", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["xctskip"])
    }

    @Test("Finding 25: an unconditional throw XCTSkip after an XCTSkipIf is Silenced")
    func throwSkipAfterSkipIf() throws {
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: """
            final class ATests: XCTestCase {
                func testSkip() throws {
                    try XCTSkipIf(env["CI"] == nil); XCTAssertEqual(f(1), 1); XCTAssertEqual(f(2), 2)
                }
            }
            """,
            head: """
            final class ATests: XCTestCase {
                func testSkip() throws {
                    try XCTSkipIf(env["CI"] == nil)
                    throw XCTSkip()
                    XCTAssertEqual(f(1), 1); XCTAssertEqual(f(2), 2)
                }
            }
            """
        )
        #expect(try RevisionPairFixture.row("AppTests.ATests/testSkip", in: result).changeClass == .silenced)
    }

    @Test("Finding 25: a second retry loop is Silenced")
    func secondRetryLoop() throws {
        let loop = "for _ in 0..<3 { if poll() { #expect(state == 1); break } }"
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: "struct S { @Test func t() { \(loop)\n#expect(other == 2) } }",
            head: "struct S { @Test func t() { \(loop)\nfor _ in 0..<3 { if poll() { #expect(other == 2); break } } } }"
        )
        let row = try RevisionPairFixture.row("AppTests.S/t()", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["retry-loop"])
    }

    @Test("Body markers are one entry per occurrence, sorted (D4)")
    func occurrencesInEntry() throws {
        let entry = try BodyFixture.xctest("""
        try XCTSkipIf(a)
        try XCTSkipUnless(b)
        XCTExpectFailure("x")
        XCTExpectFailure("y")
        """)
        #expect(entry.silenceMarkers == ["xctexpectfailure", "xctexpectfailure", "xctskip", "xctskip"])
    }
}
