import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Findings 3 and 26: suite markers reach tests in extensions of the type in any file of the
/// target, and `XCTSkip` / `XCTExpectFailure` in setUp reach every test of the class and its
/// subclasses (D4). `@available` on the type reaches extension tests too (D15).
@Suite("Suite and setUp markers across the target (D4, D15)")
struct ModuleWideSuiteMarkerTests {
    @Test("Finding 3: @Suite(.disabled) on a type silences its tests in an extension in another file")
    func extensionInAnotherFile() throws {
        let extensionFile = "extension S {\n@Test func f() { #expect(sut.value == 1) }\n}"
        let result = RevisionPairFixture.classify(
            base: ["Tests/T/A.swift": "@Suite struct S {}", "Tests/T/B.swift": extensionFile],
            head: ["Tests/T/A.swift": #"@Suite(.disabled("flaky")) struct S {}"#, "Tests/T/B.swift": extensionFile]
        )
        let row = try RevisionPairFixture.row("T.S/f()", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["disabled"])
    }

    @Test("Finding 3: the type had no @Suite before")
    func suiteAdded() throws {
        let extensionFile = "extension S {\n@Test func f() { #expect(sut.value == 1) }\n}"
        let result = RevisionPairFixture.classify(
            base: ["Tests/T/A.swift": "struct S {}", "Tests/T/B.swift": extensionFile],
            head: ["Tests/T/A.swift": "@Suite(.enabled(if: Env.ci)) struct S {}", "Tests/T/B.swift": extensionFile]
        )
        let row = try RevisionPairFixture.row("T.S/f()", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["enabled-if"])
    }

    @Test("Finding 3: @available on the type flags extension tests in other files config-dependent")
    func availabilityReachesExtensions() throws {
        let snapshot = SwiftTestInventory.snapshot(of: [
            SourceFile(path: "Tests/T/A.swift", contents: "@available(macOS 15, *) struct S {}"),
            SourceFile(path: "Tests/T/B.swift", contents: "extension S { @Test func f() {} }"),
        ])
        #expect(snapshot.entries.map(\.flags) == [[.configDependent]])
    }

    @Test("Finding 26a: a suite trait reaches a same-file extension's tests, nested suites too")
    func sameFileExtension() throws {
        let body = """
        struct Nested { @Test func deep() {} }
        @Test func inside() {}
        }
        extension ParserTests {
            @Test func inExtension() {}
        }
        extension ParserTests.Nested {
            @Test func deepExtension() {}
        }
        """
        let result = RevisionPairFixture.classifyFile(
            "Tests/T/P.swift",
            base: "@Suite struct ParserTests {\n" + body,
            head: "@Suite(.disabled(\"broken on CI\")) struct ParserTests {\n" + body
        )
        let classes = result.rows.map { "\($0.key.description) \($0.changeClass.rawValue)" }
        #expect(classes == [
            "T.ParserTests.Nested/deep() silenced",
            "T.ParserTests.Nested/deepExtension() silenced",
            "T.ParserTests/inExtension() silenced",
            "T.ParserTests/inside() silenced",
        ])
    }

    @Test("Finding 26b: throw XCTSkip in setUpWithError silences every test of the class and its subclasses")
    func setUpSkip() throws {
        let classes = """
        class ATests: XCTestCase {
            func testOne() { XCTAssertEqual(f(1), 1) }
            func testTwo() { XCTAssertEqual(f(2), 2) }
        }
        final class BTests: ATests {
            func testThree() { XCTAssertEqual(f(3), 3) }
        }
        """
        let setUp = """
        extension ATests {
            override func setUpWithError() throws { throw XCTSkip("flaky on CI") }
        }
        """
        let result = RevisionPairFixture.classify(
            base: ["Tests/T/A.swift": classes],
            head: ["Tests/T/A.swift": classes, "Tests/T/A+SetUp.swift": setUp]
        )
        let silenced = result.rows.filter { $0.changeClass == .silenced }.map(\.key.description)
        #expect(silenced == [
            "T.ATests/testOne", "T.ATests/testTwo",
            "T.BTests/testOne", "T.BTests/testThree", "T.BTests/testTwo",
        ])
        #expect(result.rows.allSatisfy { $0.silenceMarkers == ["xctskip"] })
    }

    @Test("D4: XCTExpectFailure in setUp and XCTSkip in a suite init are markers for the type's tests")
    func setUpAndInitMarkers() {
        let entries = BodyFixture.entries("""
        final class ATests: XCTestCase {
            override func setUp() { XCTExpectFailure("known") }
            func testOne() {}
        }
        struct Suite {
            init() throws { try XCTSkipIf(isCI) }
            @Test func t() {}
        }
        """)
        #expect(entries.map(\.silenceMarkers) == [["xctexpectfailure"], ["xctskip"]])
    }
}
