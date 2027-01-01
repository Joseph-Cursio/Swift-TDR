import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E106: classification with assertion helpers folded into their callers: agreement between the
/// revisions, the classes and directions a helper edit gives its callers, and what stays unchanged.
@Suite("Assertion helpers: agreement and folding (E106)")
struct AssertionHelperFoldingTests {
    private static let path = FoldFixture.mathPath

    private static func xctest(
        _ helper: String = FoldFixture.mathHelper,
        one: String = "check(2)",
        extra: String = ""
    ) -> String {
        FoldFixture.mathTests(helper, one: one, extra: extra)
    }

    private static func classify(_ base: String, _ head: String) -> ClassificationResult {
        FoldFixture.classifyMath(base, head)
    }

    private static func row(_ name: String, _ base: String, _ head: String) throws -> ClassifiedRow {
        try RevisionPairFixture.row("AppTests.MathTests/\(name)", in: classify(base, head))
    }

    // MARK: Agreement

    @Test("A helper that gains a non-test caller at head folds at neither revision: Support-affected, not looser")
    func gainsNonTestCaller() throws {
        let loosened = "func check(_ value: Int) { XCTAssertGreaterThanOrEqual(value * 2, 4) }"
        let row = try Self.row(
            "testOne", Self.xctest(),
            Self.xctest(loosened + "\n    func unrelated() { check(3) }")
        )
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses.map(\.kind) == [.helper])
        #expect(!row.flags.contains(.foldedHelper))
        #expect(row.direction == nil)
    }

    @Test("A helper moved to file scope at head folds at neither revision: Support-affected")
    func movedToFileScope() throws {
        let row = try Self.row(
            "testOne", Self.xctest(),
            Self.xctest("", extra: "func check(_ value: Int) { XCTAssertGreaterThanOrEqual(value * 2, 4) }")
        )
        #expect(row.changeClass == .supportAffected)
        #expect(!row.flags.contains(.foldedHelper))
    }

    @Test("A helper new at head is not folded: the row reads as today, with the helper as a support cause")
    func newAtHead() throws {
        let row = try Self.row("testOne", Self.xctest("", one: "XCTAssertEqual(2 * 2, 4)"), Self.xctest())
        #expect(row.changeClass.isModified)
        #expect(!row.flags.contains(.foldedHelper))
        #expect(row.supportCauses.map(\.kind) == [.helper])
    }

    @Test("A helper gutted to no assertion at head still folds: Modified-assertive, looser")
    func guttedAtHead() throws {
        let row = try Self.row("testOne", Self.xctest(), Self.xctest("func check(_ value: Int) { _ = value * 2 }"))
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.direction == .looser)
        #expect(row.flags.contains(.foldedHelper))
        #expect(row.supportCauses.isEmpty)
    }

    @Test("A test turned into a helper is a test at base, so it is no candidate there and nothing agrees: no fold")
    func testTurnedIntoHelper() {
        let base = """
            import XCTest
            final class MathTests: XCTestCase {
                func testCheck() { XCTAssertEqual(2 * 2, 4) }
                func testOne() { XCTAssertTrue(true) }
            }
            """
        let head = """
            import XCTest
            final class MathTests: XCTestCase {
                func testCheck(_ value: Int) { XCTAssertEqual(value * 2, 4) }
                func testOne() { testCheck(2) }
            }
            """
        let result = Self.classify(base, head)
        #expect(result.rows.allSatisfy { !$0.flags.contains(.foldedHelper) })
    }

    // MARK: Folding

    @Test("A corrected expectation in the helper: Modified-assertive, changed, with the helper named")
    func fixedExpectation() throws {
        let row = try Self.row(
            "testOne", Self.xctest(), Self.xctest("func check(_ value: Int) { XCTAssertEqual(value * 2, 5) }")
        )
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.direction == .changed)
        #expect(row.flags.contains(.foldedHelper))
        #expect(row.supportCauses.isEmpty)
        #expect(row.reasons.last == "assertion helper `MathTests.check` changed (E106)")
    }

    @Test("WL-1: a row carries the other file of a changed helper, not its own file or an unchanged helper's")
    func changedHelperFiles() throws {
        let checks = "Tests/AppTests/Checks.swift"
        let helper = { (name: String, body: String) in
            "import XCTest\nextension MathTests { func \(name)(_ value: Int) { \(body) } }"
        }
        let files = { (body: String) in
            [
                Self.path: Self.xctest("", one: "check(2); same(2)"),
                checks: helper("check", body),
                "Tests/AppTests/Same.swift": helper("same", "XCTAssertEqual(value * 2, 4)"),
            ]
        }
        let base = files("XCTAssertEqual(value * 2, 4)")
        let edited = RevisionPairFixture.classify(base: base, head: files("XCTAssertEqual(value * 2, 5)"))
        let row = try RevisionPairFixture.row("AppTests.MathTests/testOne", in: edited)
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.changedHelperFiles == [checks])
        #expect(RowFacts(row).changedHelperFiles == [checks])
        let other = try RevisionPairFixture.row("AppTests.MathTests/testOther", in: edited)
        #expect(other.changedHelperFiles.isEmpty)
        // D4: a helper that gains a known issue makes its caller Silenced, and is still named.
        let known = "XCTExpectFailure(); XCTAssertEqual(value * 2, 4)"
        let silenced = try RevisionPairFixture.row(
            "AppTests.MathTests/testOne", in: RevisionPairFixture.classify(base: base, head: files(known))
        )
        #expect(silenced.changeClass == .silenced)
        #expect(silenced.changedHelperFiles == [checks])
        let own = try Self.row(
            "testOne", Self.xctest(), Self.xctest("func check(_ value: Int) { XCTAssertEqual(value * 2, 5) }")
        )
        #expect(own.changedHelperFiles.isEmpty)
        #expect(own.reasons.last == "assertion helper `MathTests.check` changed (E106)")
    }

    @Test("An assertion added to the helper is stricter; a widened tolerance is looser")
    func directions() throws {
        let stricter = try Self.row(
            "testOne", Self.xctest(),
            Self.xctest("func check(_ value: Int) { XCTAssertEqual(value * 2, 4); XCTAssertGreaterThan(value, 0) }")
        )
        let tolerance = { (accuracy: String) in
            "func check(_ value: Double) { XCTAssertEqual(value * 2, 4.0, accuracy: \(accuracy)) }"
        }
        let looser = try Self.row(
            "testOne", Self.xctest(tolerance("0.01"), one: "check(2.0)"),
            Self.xctest(tolerance("0.5"), one: "check(2.0)")
        )
        #expect(stricter.changeClass == .modifiedAssertive)
        #expect(stricter.direction == .stricter)
        #expect(looser.changeClass == .modifiedAssertive)
        #expect(looser.direction == .looser)
    }

    @Test("A changed literal input in the helper reads input; a renamed parameter reads structural")
    func inputAndStructural() throws {
        let input = { (literal: String) in
            "func check(_ value: Int) { let factor = \(literal); XCTAssertEqual(value * factor, value + value) }"
        }
        let inputRow = try Self.row("testOne", Self.xctest(input("2")), Self.xctest(input("3")))
        let renamed = try Self.row(
            "testOne", Self.xctest(), Self.xctest("func check(_ number: Int) { XCTAssertEqual(number * 2, 4) }")
        )
        #expect(inputRow.changeClass == .modifiedInput)
        #expect(renamed.changeClass == .modifiedStructural)
        #expect(renamed.flags.contains(.foldedHelper))
    }

    @Test("A helper inlined into its test is gone at head, so nothing folds: the row is still Modified")
    func inlinedAtHead() throws {
        let row = try Self.row("testOne", Self.xctest(), Self.xctest("", one: "XCTAssertEqual(2 * 2, 4)"))
        #expect(row.changeClass.isModified)
        #expect(!row.flags.contains(.foldedHelper))
        #expect(row.supportCauses.map(\.kind) == [.helper])
    }

    @Test("withKnownIssue added in a Swift Testing helper makes its callers Silenced (D4)")
    func knownIssueInHelper() throws {
        let suite = { (body: String) in
            """
            import Testing
            @Suite struct MathTests {
                func expectDouble(_ value: Int) { \(body) }
                @Test func one() { expectDouble(2) }
            }
            """
        }
        let result = Self.classify(
            suite("#expect(value * 2 == 4)"),
            suite("withKnownIssue { #expect(value * 2 == 4) }")
        )
        let row = try RevisionPairFixture.row("AppTests.MathTests/one()", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["with-known-issue"])
    }

    @Test("A helper under #if, or in an extension with @available, makes its callers config-dependent (D15)")
    func configDependent() throws {
        let underIf = Self.xctest("""
            #if os(macOS)
                func check(_ value: Int) { XCTAssertEqual(value * 2, 4) }
                #endif
            """)
        let available = Self.xctest("", extra: """
            @available(macOS 13, *)
            extension MathTests {
                func check(_ value: Int) { XCTAssertEqual(value * 2, 4) }
            }
            """)
        for source in [underIf, available] {
            let entries = FoldFixture.snapshot([Self.path: source]).entries
            let one = try #require(entries.first { $0.key.name == "testOne" })
            let other = try #require(entries.first { $0.key.name == "testOther" })
            #expect(one.flags == [.foldedHelper, .configDependent])
            #expect(other.flags.isEmpty)
        }
    }

    @Test("Tests that do not call the helper keep their raw hashes and lose its support cause: Unchanged")
    func nonCallersUnchanged() throws {
        let head = Self.xctest("func check(_ value: Int) { XCTAssertEqual(value * 2, 5) }")
        let other = try Self.row("testOther", Self.xctest(), head)
        #expect(other.changeClass == .unchanged)
        #expect(other.supportCauses.isEmpty)
        let entries = FoldFixture.snapshot([Self.path: Self.xctest()]).entries
        let plain = SwiftTestInventory.snapshot(of: [SourceFile(path: Self.path, contents: Self.xctest())]).entries
        let folded = try #require(entries.first { $0.key.name == "testOther" })
        let unfolded = try #require(plain.first { $0.key.name == "testOther" })
        #expect(folded == unfolded)
    }

    @Test("d13-2 defect 1: a trailing early return added after the helper call is no new early return")
    func trailingReturnIsNotLooser() throws {
        let row = try Self.row(
            "testOne", Self.xctest(),
            Self.xctest(one: "check(2); if isDone() { return }")
        )
        #expect(row.flags.contains(.foldedHelper))
        #expect(row.changeClass == .modifiedStructural, "\(row.changeClass) \(row.reasons)")
        #expect(row.direction == nil)
    }

    @Test("d13-2 defect 2: a caller's local named like the helper's tolerance is not captured: input")
    func callerLocalNotCaptured() throws {
        let helper = """
            let tolerance = 0.01
                func check(_ value: Double) { XCTAssertEqual(value, 1.0, accuracy: tolerance) }
            """
        let row = try Self.row(
            "testOne", Self.xctest(helper, one: "let tolerance = 0.000001; check(1.0 + tolerance)"),
            Self.xctest(helper, one: "let tolerance = 0.001; check(1.0 + tolerance)")
        )
        #expect(row.changeClass == .modifiedInput)
        #expect(row.flags.contains(.foldedHelper))
    }

    @Test("ID-5: a test renamed in the PR that also edits its helper still pairs on its raw body and reads Modified")
    func renameWithHelperEdit() throws {
        let head = Self.xctest("func check(_ value: Int) { XCTAssertEqual(value * 2, 5) }")
            .replacingOccurrences(of: "func testOne()", with: "func testOneRenamed()")
        let row = try Self.row("testOneRenamed", Self.xctest(), head)
        #expect(row.match?.method == .identicalBody)
        #expect(row.baseKey?.name == "testOne")
        #expect(row.changeClass == .modifiedAssertive)
    }
}
