/// ``MovedTestReachTests``: what a file's own extensions, and a subclass's overrides, mean for a moved test.
enum MovedTestReachCases {
    /// Two files, each with `x` or `y` and a test of its own; `test` moves from the first to the second.
    private static func moving(
        _ name: String, _ test: String, past x: String, to y: String, isMarked: Bool = false
    ) -> MovedTestReachTests.Case {
        func files(_ first: String, _ second: String) -> [String: String] {
            [
                MovedTestReachTests.lib + "X.swift": x + "\n" + MovedTestReachTests.suite("A", first),
                MovedTestReachTests.lib + "Y.swift": y + "\n" + MovedTestReachTests.suite("B", second),
            ]
        }
        return MovedTestReachTests.Case(
            testDescription: name,
            base: files(test, ""),
            head: files("", test),
            marked: isMarked ? ["LibTests.B/free()": MovedTestReachTests.lib + "Y.swift"] : [:]
        )
    }

    private static func want(_ limit: Int) -> String { "extension Lib { static func want() -> Int { \(limit) } }" }

    private static func isTen(_ body: String) -> String { "extension Int { fileprivate var isTen: Bool { \(body) } }" }

    private static let ledger = "private extension Ledger { static func sample() -> Int { 1 } }\n"
        + MovedTestReachTests.suite("Z", "@Test func z() { #expect(Ledger.sample() == rate()) }")
    private static let inner = "enum Outer { struct Inner { static func sample() -> Int { 1 } } }\n"
        + MovedTestReachTests.suite("Z", "@Test func z() { #expect(Outer.Inner.sample() == rate()) }")

    /// Nothing moves: a type of the target, or of a library, gains its first test in a new file.
    private static func becomesASuite(_ name: String, _ stays: String, _ type: String) -> MovedTestReachTests.Case {
        let new = "extension \(type) { @Test func q() { #expect(rate() == 7) } }"
        let file = MovedTestReachTests.lib + "Z.swift"
        return MovedTestReachTests.Case(
            testDescription: name,
            base: [file: stays],
            head: [file: stays, MovedTestReachTests.lib + "New.swift": new]
        )
    }

    private static func check(_ type: String, _ access: String, _ body: String) -> String {
        "\(access == "private" ? "private " : "")extension \(type) { "
            + "\(access == "private" ? "" : access + " ")func check(_ v: Int) -> Bool { \(body) } }"
    }

    private static let newTest = "extension Lib { @Test func q() { #expect(rate() == 7) } }"
    private static let global = "func check(_ v: Int) -> Bool { v > 0 }"

    /// `example` with one more file, at head only unless `inBase`.
    private static func withNew(
        _ name: String, _ text: String, _ example: MovedTestReachTests.Case, inBase: Bool = false
    ) -> MovedTestReachTests.Case {
        var changed = example
        changed.testDescription = name
        changed.head[MovedTestReachTests.lib + "New.swift"] = text
        changed.base[MovedTestReachTests.lib + "New.swift"] = inBase ? text : nil
        return changed
    }

    private static let bare = "@Test func free() { #expect(check(rate())) }"
    private static let own = "@Test func free() { #expect(self.check(rate())) }"

    static let inherited: [MovedTestReachTests.Case] = [
        moving(
            "a private extension of a library's type, by a bare name", bare,
            past: check("Checking", "private", "v == 10"), to: check("Checking", "private", "true"), isMarked: true
        ),
        moving(
            "a fileprivate member of a library's type, through self", own,
            past: check("Checking", "fileprivate", "v == 10"), to: check("Checking", "fileprivate", "true"),
            isMarked: true
        ),
        moving(
            "a private extension of a library's type that is the same", bare,
            past: check("Checking", "private", "v == 10"), to: check("Checking", "private", "v == 10")
        ),
        becomesASuite("a library type gains its first test elsewhere", ledger, "Ledger"),
        withNew("while the extended type gains a test", newTest, moving(
            "", wants, past: "private " + want(10), to: "private " + want(20), isMarked: true
        )),
        withNew("while the extended type gains a test, the same", newTest, moving(
            "", wants, past: "private " + want(10), to: "private " + want(10)
        )),
        withNew("past a global of an inherited member's name", global, moving(
            "", bare, past: check("Checking", "private", "v == 10"), to: check("Checking", "private", "true"),
            isMarked: true
        ), inBase: true),
        withNew("past a global of an inherited member's name, the same", global, moving(
            "", bare, past: check("Checking", "private", "v == 10"), to: check("Checking", "private", "v == 10")
        ), inBase: true),
        becomesASuite("a nested type gains its first test elsewhere", inner, "Outer.Inner"),
    ]

    private static let wants = "@Test func free() { #expect(rate() == Lib.want()) }"
    private static let member = "@Test func free() { #expect(rate().isTen) }"
    private static let usesLib = "@Test func free() { #expect(Lib.rate() == 10) }"
    private static let stubRuns = "@Test func free() { #expect(Stub().run() == rate()) }"

    static let extensions: [MovedTestReachTests.Case] = [
        moving(
            "private extensions that differ", wants,
            past: "private " + want(10), to: "private " + want(20), isMarked: true
        ),
        moving("private extensions that are the same", wants, past: "private " + want(10), to: "private " + want(10)),
        moving("private extensions it doesn't use", usesLib, past: "private " + want(10), to: "private " + want(20)),
        moving(
            "a value's fileprivate member that differs", member,
            past: isTen("self == 10"), to: isTen("true"), isMarked: true
        ),
        moving("a value's fileprivate member that is the same", member, past: isTen("true"), to: isTen("true")),
        moving(
            "away from the file of a type with private members", stubRuns,
            past: "struct Stub { private let unused = 1; func run() -> Int { 10 } }", to: ""
        ),
    ]

    private static func checks(_ limit: Int, _ test: String = "") -> String {
        "final class Checks\(limit): Base {\noverride func want() -> Int { \(limit) }\n\(test)\n"
            + "func testOwn\(limit)() { XCTAssertGreaterThan(rate(), \(limit)) }\n}\n"
    }

    private static let base = """
    class Base: XCTestCase {
        func want() -> Int { 0 }
        func check() { XCTAssertEqual(rate(), want()) }
    }

    """
    private static let testChecks = "func testChecks() { check() }"

    static let overrides: [MovedTestReachTests.Case] = [
        MovedTestReachTests.one(
            "to a class that overrides what the superclass's helper calls",
            [base, checks(10, testChecks), checks(20)],
            [base, checks(10), checks(20, testChecks)],
            marked: "LibTests.Checks20/testChecks"
        ),
    ]
}
