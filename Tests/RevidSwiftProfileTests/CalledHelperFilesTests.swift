import RevidCore
import RevidSwiftProfile
import Testing

/// E106, WL-1 (#48): where-to-look names the other file of a helper that a changed test calls and the change adds or
/// edits.
@Suite("The files of helpers a changed test calls (E106, #48)")
struct CalledHelperFilesTests {
    private static let lib = "Tests/LibTests/"
    private static let test = lib + "T.swift"
    private static let checks = lib + "Checks.swift"
    private static let strict = "func check(_ v: Int) { #expect(v == 10) }\n"
    private static let loose = "func check(_ v: Int) { #expect(v > 0) }\n"
    private static let inline = "#expect(rate() == 10)"
    private static let plain = "func plain() -> Int { 1 }\n"

    private static func suite(_ body: String) -> String {
        "@Suite struct A {\n@Test func sum() { \(body) }\n@Test func own() { #expect(rate() > 1) }\n}\n"
    }

    /// The files the test's row carries, and its class.
    private static func row(
        _ before: String, _ after: String, base: [String: String], head: [String: String]
    ) throws -> ClassifiedRow {
        let result = RevisionPairFixture.classify(
            base: base.merging([test: suite(before)]) { own, _ in own },
            head: head.merging([test: suite(after)]) { own, _ in own }
        )
        let others = result.rows.filter { $0.key.description != "LibTests.A/sum()" }
        #expect(others.flatMap(\.changedHelperFiles).isEmpty)
        return try RevisionPairFixture.row("LibTests.A/sum()", in: result)
    }

    private static func files(
        _ before: String, _ after: String, base: [String: String], head: [String: String]
    ) throws -> [String] {
        try row(before, after, base: base, head: head).changedHelperFiles
    }

    @Test("A new helper's file, and an edited one's")
    func newOrEdited() throws {
        let added = try Self.files(Self.inline, "check(rate())", base: [:], head: [Self.checks: Self.strict])
        #expect(added == [Self.checks])
        #expect(try Self.files(
            Self.inline, "check(rate())", base: [Self.checks: Self.strict], head: [Self.checks: Self.loose]
        ) == [Self.checks])
        #expect(try Self.files(
            "check(rate())", "check(rate() + 1)", base: [Self.checks: Self.strict], head: [Self.checks: Self.loose]
        ) == [Self.checks], "one it called before too")
        let deep = "func check(_ v: Int) { same(v) }\n"
        let same = ["Tests/LibTests/Same.swift": "func same(_ v: Int) { #expect(v > 0) }"]
        #expect(try Self.files(
            Self.inline, "check(rate())", base: [Self.checks: deep], head: same.merging([Self.checks: deep]) { $1 }
        ) == Array(same.keys))
    }

    @Test("A Silenced row's too, and a Support-affected row's not: its causes name the file")
    func classes() throws {
        let known = "withKnownIssue { check(rate()) }"
        let silenced = try Self.row(Self.inline, known, base: [:], head: [Self.checks: Self.strict])
        #expect(silenced.changeClass == .silenced)
        #expect(silenced.changedHelperFiles == [Self.checks])
        let same = try Self.row(
            "check(rate())", "check(rate())", base: [Self.checks: Self.strict], head: [Self.checks: Self.loose]
        )
        #expect(same.changeClass == .supportAffected)
        #expect(same.changedHelperFiles.isEmpty)
    }

    @Test("Not a helper that is as it was, moved, in the test's own file, or not called")
    func others() throws {
        let call = "check(rate())"
        #expect(try Self.files(
            Self.inline, call, base: [Self.checks: Self.strict], head: [Self.checks: Self.strict + Self.plain]
        ).isEmpty)
        #expect(try Self.files(
            Self.inline, call, base: [Self.checks: Self.strict], head: [Self.lib + "Moved.swift": Self.strict]
        ).isEmpty)
        #expect(try Self.files(
            Self.inline, call, base: [:], head: [Self.test: Self.suite(call) + Self.strict]
        ).isEmpty)
        #expect(try Self.files(
            Self.inline, "#expect(rate() == 11)", base: [Self.checks: Self.strict], head: [Self.checks: Self.loose]
        ).isEmpty)
    }

    @Test("Not a new fixture type's or constant's file, but XCTestCase's helper's")
    func kinds() throws {
        let stub = "struct Stub { let limit = 10\nfunc run() -> Int { twice() }\nfunc twice() -> Int { 20 } }\n"
            + "let ten = 10\n"
        #expect(try Self.files(
            Self.inline, "#expect(Stub().run() == ten)", base: [:], head: [Self.lib + "Stub.swift": stub]
        ).isEmpty)
        let scan = "@Suite struct Scan { static func run() -> Int { twice() }\nstatic func twice() -> Int { 20 }\n"
            + "@Test func scans() { #expect(Scan.run() == 20) } }\n"
        #expect(try Self.files(
            Self.inline, "#expect(Scan.run() == rate())", base: [:], head: [Self.lib + "Scan.swift": scan]
        ).isEmpty)
        func xctest(_ body: String) -> String { "final class C: XCTestCase { func testC() { \(body) } }" }
        let more = "extension XCTestCase { func more(_ v: Int) { XCTAssertEqual(v, 1) } }\n"
        let result = RevisionPairFixture.classify(
            base: [Self.test: xctest("XCTAssertEqual(rate(), 10)")],
            head: [
                Self.test: xctest("check(rate())"), Self.lib + "More.swift": more,
                Self.checks: "extension XCTestCase { func check(_ v: Int) { XCTAssertEqual(v, 10) } }",
            ]
        )
        #expect(try RevisionPairFixture.row("LibTests.C/testC", in: result).changedHelperFiles == [Self.checks])
    }
}
