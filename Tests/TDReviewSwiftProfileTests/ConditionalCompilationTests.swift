import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Findings 1 and 2: `#if` around an assertion is a condition (D12), and a test declaration
/// inside `#if` carries the `conditional-compilation` marker (D4).
@Suite("Conditional compilation (D4, D12, D15)")
struct ConditionalCompilationTests {
    private static let path = "Tests/AppTests/T.swift"

    @Test("Finding 1: wrapping an assertion in #if false is assertive/looser", arguments: ["false", "DEBUG"])
    func assertionUnderIf(condition: String) throws {
        let comparison = try BodyFixture.compare(
            "#expect(sut.value == 1)",
            "#if \(condition)\n#expect(sut.value == 1)\n#endif"
        )
        BodyFixture.expectAssertive(comparison, .looser, reasons: ["assertion now conditional"])
    }

    @Test("Finding 1: an assertion inside #if is conditional; removing the #if is stricter")
    func conditionalFact() throws {
        let facts = try BodyFixture.facts("#if os(macOS)\n#expect(x == 1)\n#else\n#expect(x == 2)\n#endif")
        #expect(facts.assertions.map(\.isConditional) == [true, true])
        let comparison = try BodyFixture.compare("#if DEBUG\n#expect(x == 1)\n#endif", "#expect(x == 1)")
        BodyFixture.expectAssertive(comparison, .stricter, reasons: ["assertion no longer conditional"])
    }

    @Test("Finding 2: a test declaration inside #if carries the conditional-compilation marker")
    func markerOnDeclaration() throws {
        let entries = BodyFixture.entries("""
        #if DEBUG
        @Test func debugOnly() {}
        #endif
        struct S {
            #if os(macOS)
            @Test func macOnly() {}
            #endif
            @Test func always() {}
        }
        #if false
        final class XTests: XCTestCase { func testX() {} }
        #endif
        """)
        #expect(entries.map(\.key.name) == ["debugOnly()", "macOnly()", "always()", "testX"])
        // Revised D4: `#if false` also gives `compiled-out`.
        #expect(entries.map(\.silenceMarkers) == [
            ["conditional-compilation"], ["conditional-compilation"], [], ["compiled-out", "conditional-compilation"],
        ])
    }

    @Test("Finding 2: wrapping a whole test in #if false is Silenced, not Unchanged")
    func wrappedTestIsSilenced() throws {
        let test = "@Test func f() { #expect(sut.value == 1) }"
        let result = RevisionPairFixture.classifyFile(Self.path, base: test, head: "#if false\n\(test)\n#endif")
        let row = try RevisionPairFixture.row("AppTests/f()", in: result)
        #expect(row.changeClass == .silenced)
        // Revised D4: `#if false` also gives `compiled-out`.
        #expect(row.silenceMarkers == ["compiled-out", "conditional-compilation"])
        #expect(row.flags.contains(.configDependent))
    }
}
