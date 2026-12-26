/// ``MovedTestReachTests``: what a moved test gets from extensions of types its target doesn't declare, and from the
/// types its suite inherits from.
enum MovedTestMemberCases {
    private static let lib = "Tests/LibTests/T.swift"
    private static let other = "Tests/OtherTests/O.swift"

    private static let sum = "@Test func sum() { #expect(rate().isTen) }"
    private static let ten = "extension Int { var isTen: Bool { self == 10 } }\n"
    private static let any = "extension Int { var isTen: Bool { true } }\n"

    /// `test` moves from a suite of one target, below `x`, to one of another, below `y`.
    private static func across(
        _ name: String, _ test: String, past x: String, to y: String, marked: Bool = false
    ) -> MovedTestReachTests.Case {
        MovedTestReachTests.Case(
            testDescription: name,
            base: [lib: x + MovedTestReachTests.suite("A", test), other: y + MovedTestReachTests.suite("Bee")],
            head: [lib: x + MovedTestReachTests.suite("A"), other: y + MovedTestReachTests.suite("Bee", test)],
            marked: marked ? ["OtherTests.Bee/sum()": other] : [:]
        )
    }

    static let members: [MovedTestReachTests.Case] = [
        across("a value's member that differs in the other target", sum, past: ten, to: any, marked: true),
        across("a value's member that is the same in the other target", sum, past: ten, to: ten),
        across("a value's member only the old target declares", sum, past: ten, to: ""),
        across("a value's member only the new target declares", sum, past: "", to: any),
        across(
            "a value's member that the targets give two types", sum,
            past: ten, to: any.replacing("Int", with: "Rate")
        ),
        across(
            "a value's member its helper uses", "@Test func sum() { #expect(ok()) }",
            past: ten + "func ok() -> Bool { rate().isTen }\n", to: any + "func ok() -> Bool { rate().isTen }\n",
            marked: true
        ),
        across("past a member it doesn't use", "@Test func sum() { #expect(rate() == 10) }", past: ten, to: any),
        across(
            "past a member of the same name of a type the targets declare", sum,
            past: "struct Rate { var isTen: Bool { true } }\n", to: "struct Rate { var isTen: Bool { false } }\n"
        ),
        across(
            "a value's member that the new target also overloads", near,
            past: nearly, to: nearly + "extension Int { func near(_ v: Int, by d: Int) -> Bool { true } }\n"
        ),
        across(
            "a value's member that the new target also overloads for another type", near,
            past: nearly, to: nearly + "extension Int { func near(_ v: Double) -> Bool { true } }\n"
        ),
        across("a function of a value that differs", near, past: nearly, to: anywhere, marked: true),
        across("a type's member, past another type's", mock, past: mocks(1, 1), to: mocks(1, 2)),
        across("a type's member that differs", mock, past: mocks(1, 1), to: mocks(2, 1), marked: true),
        across(
            "a member of a new value of a type, past another type's",
            "@Test func sum() { #expect(Account(1).twice == rate()) }",
            past: "extension User { var twice: Int { 1 } }\n", to: "extension User { var twice: Int { 2 } }\n"
        ),
        across(
            "a global that an enum calls, past a member of its raw type",
            "@Test func sum() { #expect(rate() > Kind.a.limit) }",
            past: kind + "func cap(_ v: Int) -> Int { v }\n", to: kind + "func cap(_ v: Int) -> Int { v - 9 }\n",
            marked: true
        ),
    ]

    private static let near = "@Test func sum() { #expect(rate().near(10)) }"
    private static let nearly = "extension Int { func near(_ v: Int) -> Bool { self == v } }\n"
    private static let anywhere = "extension Int { func near(_ v: Int) -> Bool { true } }\n"
    private static let mock = "@Test func sum() { #expect(Account.mock().total == rate()) }"
    private static let kind = "enum Kind: String { case a; var limit: Int { cap(3) } }\n"
        + "extension String { func cap() -> String { uppercased() } }\n"

    private static func mocks(_ account: Int, _ user: Int) -> String {
        "extension Account { static func mock() -> Account { Account(\(account)) } }\n"
            + "extension User { static func mock() -> User { User(\(user)) } }\n"
    }

    /// `body` in a test that moves with its text between two targets' classes, which stay.
    private static func classes(
        _ name: String, past x: String, to y: String, marked: Bool = false
    ) -> MovedTestReachTests.Case {
        func file(_ helpers: String, _ name: String, _ test: String) -> String {
            "\(helpers)\nfinal class \(name): XCTestCase {\n\(test)\n"
                + "func testOwn\(name)() { XCTAssertGreaterThan(rate(), \(name.count)) }\n}\n"
        }
        let test = "func testSum() { check(rate()) }"
        return MovedTestReachTests.Case(
            testDescription: name,
            base: [lib: file(x, "A", test), other: file(y, "Bee", "")],
            head: [lib: file(x, "A", ""), other: file(y, "Bee", test)],
            marked: marked ? ["OtherTests.Bee/testSum": other] : [:]
        )
    }

    private static func check(_ body: String) -> String {
        "extension XCTestCase { func check(_ v: Int) { \(body) } }"
    }

    private static let strict = check("XCTAssertEqual(v, 10)")

    static let testCases: [MovedTestReachTests.Case] = [
        classes("XCTestCase's helper that differs in the other target", past: strict, to: check("_ = v"), marked: true),
        classes("XCTestCase's helper that is the same in the other target", past: strict, to: strict),
        classes(
            "past another helper of XCTestCase",
            past: strict, to: strict + "\nextension XCTestCase { func wait() { sleep(1) } }"
        ),
        classes(
            "XCTestCase's helper, past a global of its name",
            past: strict + "\nfunc check(_ v: Int) { _ = v }", to: strict + "\nfunc check(_ v: Int) { _ = v + 1 }"
        ),
    ]

    private static let text = "func ok(_ v: String) -> Bool { v.isEmpty }"

    /// `test` moves between two targets' suites, which both have `member` and inherit from `parent`, with `x` and `y`
    /// beside them.
    private static func inheriting(
        _ name: String,
        _ parent: String,
        _ member: String,
        past x: String,
        to y: String,
        marked: Bool = false,
        test: String = "@Test func sum() { #expect(ok(rate())) }"
    ) -> MovedTestReachTests.Case {
        func file(_ beside: String, _ name: String, _ test: String) -> String {
            beside + "\n@Suite struct \(name): \(parent) {\n\(member)\n\(test)\n"
                + "@Test func own\(name)() { #expect(rate() > \(name.count)) }\n}\n"
        }
        return MovedTestReachTests.Case(
            testDescription: name,
            base: [lib: file(x, "A", test), other: file(y, "Bee", "")],
            head: [lib: file(x, "A", ""), other: file(y, "Bee", test)],
            marked: marked ? ["OtherTests.Bee/sum()": other] : [:]
        )
    }

    private static func ok(_ access: String, _ type: String, _ body: String) -> String {
        "\(access)extension \(type) { func ok(_ v: Int) -> Bool { \(body) } }"
    }

    static let overloads: [MovedTestReachTests.Case] = [
        inheriting(
            "a library protocol's overload, beside the suite's own", "Checking", text,
            past: ok("", "Checking", "v == 10"), to: ok("", "Checking", "true"), marked: true
        ),
        inheriting(
            "a library protocol's overload that is the same", "Checking", text,
            past: ok("", "Checking", "v == 10"), to: ok("", "Checking", "v == 10")
        ),
        // Whether the library calls the default can't be told, so it counts (as a superclass's members do).
        inheriting(
            "a library protocol's default that the library calls", "Checking", "",
            past: ok("", "Checking", "v == 10"), to: ok("", "Checking", "true"), marked: true,
            test: "@Test func sum() { run(self) }"
        ),
        inheriting(
            "a private overload of a protocol the target declares", "Checks", text,
            past: "protocol Checks {}\n" + ok("private ", "Checks", "v == 10"),
            to: "protocol Checks {}\n" + ok("private ", "Checks", "true"), marked: true
        ),
        MovedTestReachTests.one(
            "to a suite that gives a protocol's helper another limit",
            limits("@Test func sum() { #expect(ok(rate())) }", ""),
            limits("", "@Test func sum() { #expect(ok(rate())) }"),
            marked: "LibTests.Bee/sum()"
        ),
        subclasses("a private overload of a superclass, beside the class's own", text, marked: true),
        subclasses(
            "a private overload of a superclass that the class overrides",
            "override func ok(_ v: Int) -> Bool { false }"
        ),
    ]

    /// Two suites with their own `limit`, which a helper of the protocol both adopt reads.
    private static func limits(_ first: String, _ second: String) -> [String] {
        [
            "protocol Limited { var limit: Int { get } }\n",
            "extension Limited { func ok(_ v: Int) -> Bool { v < limit } }\n",
            MovedTestReachTests.suite("A", "var limit: Int { 11 }", first), "extension A: Limited {}\n",
            MovedTestReachTests.suite("Bee", "var limit: Int { 99 }", second), "extension Bee: Limited {}\n",
        ]
    }

    /// Each target has a `Base` of the same text, and a file with a `private` helper of it that differs.
    private static func subclasses(_ name: String, _ member: String, marked: Bool = false) -> MovedTestReachTests.Case {
        func file(_ body: String, _ name: String, _ test: String) -> String {
            "class Base: XCTestCase {}\n\(ok("private ", "Base", body))\n"
                + "final class \(name): Base {\n\(member)\n\(test)\n"
                + "func testOwn\(name)() { XCTAssertGreaterThan(rate(), \(name.count)) }\n}\n"
        }
        let test = "func testSum() { XCTAssertTrue(ok(rate())) }"
        return MovedTestReachTests.Case(
            testDescription: name,
            base: [lib: file("v == 10", "A", test), other: file("true", "Bee", "")],
            head: [lib: file("v == 10", "A", ""), other: file("true", "Bee", test)],
            marked: marked ? ["OtherTests.Bee/testSum": other] : [:]
        )
    }
}
