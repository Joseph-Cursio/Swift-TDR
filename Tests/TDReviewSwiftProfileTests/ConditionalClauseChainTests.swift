import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Round-2 inventory findings on D4 / D7: one `conditional-compilation` marker per enclosing
/// `#if` clause, `compiled-out` for a clause that can never be active, the clause chain as
/// traits, and an inherited XCTest identity placed by its subclass too.
@Suite("#if clause chains (D4, D7, D21)")
struct ConditionalClauseChainTests {
    private static let path = "Tests/AppTests/T.swift"

    private static func wrapped(_ body: String) -> String {
        "#if canImport(Testing)\nimport Testing\nstruct S {\n\(body)\n}\n#endif"
    }

    @Test(
        "Newly nesting a test in another #if inside an #if file is Silenced",
        arguments: [
            ("DEBUG", ["conditional-compilation"]),
            ("false", ["compiled-out", "conditional-compilation"]),
        ]
    )
    func newlyNested(condition: String, markers: [String]) throws {
        let test = "@Test func nested() { #expect(sut.value == 1) }"
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: Self.wrapped(test),
            head: Self.wrapped("#if \(condition)\n\(test)\n#endif")
        )
        let row = try RevisionPairFixture.row("AppTests.S/nested()", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == markers)
    }

    @Test("Changing #if DEBUG around a test to #if false is Silenced (compiled-out)")
    func conditionBecomesFalse() throws {
        let test = "@Test func gated() { #expect(sut.value == 1) }"
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: Self.wrapped("#if DEBUG\n\(test)\n#endif"),
            head: Self.wrapped("#if false\n\(test)\n#endif")
        )
        let row = try RevisionPairFixture.row("AppTests.S/gated()", in: result)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["compiled-out"])
    }

    @Test("Moving a test from #if os(macOS) into its #else is Support-affected (trait)")
    func movedToElse() throws {
        let test = "@Test func moved() { #expect(sut.value == 1) }"
        let result = RevisionPairFixture.classifyFile(
            Self.path,
            base: Self.wrapped("#if os(macOS)\n\(test)\n#else\n@Test func other() {}\n#endif"),
            head: Self.wrapped("#if os(macOS)\n@Test func other() {}\n#else\n\(test)\n#endif")
        )
        let row = try RevisionPairFixture.row("AppTests.S/moved()", in: result)
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses.contains { $0.kind == .trait })
    }

    @Test("Markers and traits per clause: nesting, #else, #if 0 and the #else of #if true")
    func markersAndTraits() throws {
        let entries = BodyFixture.entries("""
        #if os(macOS)
        #if DEBUG
        @Test func nested() {}
        #endif
        #else
        @Test func otherwise() {}
        #endif
        #if 0
        @Test func zero() {}
        #endif
        #if true
        @Test func live() {}
        #else
        @Test func dead() {}
        #endif
        """)
        #expect(entries.map(\.key.name) == ["nested()", "otherwise()", "zero()", "live()", "dead()"])
        #expect(entries.map(\.silenceMarkers) == [
            ["conditional-compilation", "conditional-compilation"],
            ["conditional-compilation"],
            ["compiled-out", "conditional-compilation"],
            ["conditional-compilation"],
            ["compiled-out", "conditional-compilation"],
        ])
        #expect(entries.map(\.traits) == [
            ["#if os(macOS)", "#if DEBUG"],
            ["#if os(macOS) #else"],
            ["#if 0"],
            ["#if true"],
            ["#if true #else"],
        ])
    }

    @Test("Wrapping an XCTest subclass in #if false silences its inherited tests too (D4, D21)")
    func inheritedPlacement() throws {
        let base = """
        class Base: XCTestCase { func testShared() { XCTAssertEqual(sut.value, 1) } }
        final class Sub: Base { func testOwn() { XCTAssertEqual(sut.value, 2) } }
        """
        let head = """
        class Base: XCTestCase { func testShared() { XCTAssertEqual(sut.value, 1) } }
        #if false
        final class Sub: Base { func testOwn() { XCTAssertEqual(sut.value, 2) } }
        #endif
        """
        let result = RevisionPairFixture.classifyFile(Self.path, base: base, head: head)
        for key in ["AppTests.Sub/testOwn", "AppTests.Sub/testShared"] {
            let row = try RevisionPairFixture.row(key, in: result)
            #expect(row.changeClass == .silenced, "\(key)")
            #expect(row.silenceMarkers == ["compiled-out", "conditional-compilation"], "\(key)")
        }
        #expect(try RevisionPairFixture.row("AppTests.Base/testShared", in: result).changeClass != .silenced)
    }

    @Test("A base class and its subclass inside the same #if give one marker, not two")
    func sharedClauseCountsOnce() throws {
        let entries = BodyFixture.entries("""
        #if canImport(XCTest)
        class Base: XCTestCase { func testShared() {} }
        final class Sub: Base {}
        #endif
        """)
        let inherited = try #require(entries.first { $0.key.description == "LedgerTests.Sub/testShared" })
        #expect(inherited.silenceMarkers == ["conditional-compilation"])
        #expect(inherited.traits == ["#if canImport(XCTest)"])
    }
}
