import TDReviewCore
import TDReviewSwiftProfile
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
        let same = Self.lib + "Same.swift"
        #expect(try Self.files(
            Self.inline, "check(rate())",
            base: [Self.checks: deep, same: "func same(_ v: Int) { #expect(v == 10) }"],
            head: [Self.checks: deep, same: "func same(_ v: Int) { #expect(v > 0) }"]
        ) == [same])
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

    private static let near = "func check(_ v: Double, within d: Double) { #expect(abs(v) < d) }\n"
    private static let text = "func check(_ v: String) { #expect(v.isEmpty) }\n"
    private static let later = "func check(_ v: Int) async { #expect(v == 10) }\n"

    private static let timed = "func check(times: Int = 1, _ body: () -> Int) { #expect(body() == times) }\n"

    /// A test's edit beside a file that stays, and one that the change adds.
    struct Edit: CustomTestStringConvertible, Sendable {
        var before = CalledHelperFilesTests.inline
        var after: String
        var stays = ""
        var adds: String
        /// The added file is where to look.
        var isNamed = false

        var testDescription: String { "\(after) beside \(stays), with \(adds)" }
    }

    private static let edits: [Edit] = [
        Edit(before: "check(1)", after: "check(2)", stays: strict, adds: near),
        Edit(before: "check(1)", after: "check(2, within: 1)", stays: strict, adds: near, isNamed: true),
        Edit(before: "check(1)", after: "check(2)", stays: strict, adds: text),
        Edit(before: "check(1)", after: "check(2)", adds: strict),
        Edit(after: "check(2)", adds: text + strict),
        Edit(after: "check(2)", adds: "let check: (Int) -> Void = { _ in }\n"),
        Edit(after: "check(2)", adds: later),
        Edit(after: "await check(2)", adds: later, isNamed: true),
        Edit(after: "#expect(await rate() == check(2))", adds: later, isNamed: true),
        Edit(after: "async let done = check(2); await done", adds: later, isNamed: true),
        Edit(after: "[2].forEach { check($0) }", adds: strict, isNamed: true),
        Edit(after: "[2].forEach(check)", adds: strict),
        Edit(
            before: "check { 1 }", after: "check { 2 }",
            stays: "typealias Body = () -> Int\nfunc check(_ body: Body) {}\n", adds: timed
        ),
        Edit(
            before: "check({ 1 })", after: "check({ 2 })",
            stays: "func check<Body>(_ body: Body?) {}\n", adds: timed
        ),
        Edit(after: "check { 2 }", adds: timed, isNamed: true),
        Edit(after: "check { 2 }", adds: "typealias Body = () -> Int\nfunc check(_ body: Body) {}\n"),
    ]

    @Test("Not a function that the call can't be of, nor one of several that it may be", arguments: edits)
    func binding(edit: Edit) throws {
        let added = Self.lib + "New.swift"
        let named = try Self.files(
            edit.before, edit.after,
            base: [Self.checks: edit.stays], head: [Self.checks: edit.stays, added: edit.adds]
        )
        #expect(named == (edit.isNamed ? [added] : []))
    }

    @Test("Not an overload of XCTest's function")
    func assertions() throws {
        func xctest(_ code: Int) -> String {
            "final class C: XCTestCase { func testC() { XCTAssertThrowsError(try boom()) { check($0, \(code)) } } }"
        }
        let overload = "func XCTAssertThrowsError<T>(_ e: @autoclosure () throws -> T, _ then: (Error) -> Void) {}"
        for added in [overload, overload.replacing(") {}", with: ") async {}")] {
            let result = RevisionPairFixture.classify(
                base: [Self.test: xctest(2)], head: [Self.test: xctest(3), Self.lib + "Async.swift": added]
            )
            let row = try RevisionPairFixture.row("LibTests.C/testC", in: result)
            #expect(![.unchanged, .supportAffected].contains(row.changeClass))
            #expect(row.changedHelperFiles.isEmpty)
        }
    }

    @Test("Not an overload of a function that base called and another module declares, whatever else has its name")
    func outside() throws {
        let added = Self.lib + "New.swift"
        func files(_ stays: String, _ adds: String = Self.strict) throws -> [String] {
            try Self.files(
                "check(1)", "check(2)", base: [Self.checks: stays], head: [Self.checks: stays, added: adds]
            )
        }
        #expect(try files("struct Spy { var check: Int? }\n").isEmpty)
        #expect(try files("struct Fake { func check(_ v: Int) {} }\n").isEmpty)
        #expect(try files(Self.near).isEmpty, "the target's own overload that base's call can't be of")
        let spy = "final class Spy { func check(_ v: Int) {}\nfunc run() { check(3) } }\n"
        #expect(try Self.files(
            Self.inline, "check(rate())", base: [Self.checks: spy], head: [Self.checks: spy, added: Self.strict]
        ) == [added], "every call at base was of a declaration of the target")
    }
}
