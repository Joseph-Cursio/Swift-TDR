import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E148 (#111): a stricter check doesn't hide that the test tries another value than it did.
@Suite("E148: an input that is swapped beside a stricter check")
struct SwappedInputTests {
    private static let path = "Tests/AppTests/PriceTests.swift"
    private static let swapped = "literal input changed"

    private static func row(_ base: String, _ head: String) throws -> ClassifiedRow {
        func file(_ body: String) -> String { "import Testing\n@Test func caps() throws {\n\(body)\n}" }
        let result = RevisionPairFixture.classifyFile(path, base: file(base), head: file(head))
        return try #require(result.rows.first)
    }

    @Test("The test tries another value", arguments: [
        ("#expect(make(5) <= 500)", "#expect(make(600) <= 500); #expect(Bool(true))"),
        ("#expect(make(5) <= 500)", "#expect(make(600) == 500)"),
        ("let size = 5\n#expect(make(size) <= 500)", "let size = 600\n#expect(make(size) <= 500)\n#expect(ready())"),
        ("#expect(make(true) <= 500)", "#expect(make(false) <= 500); #expect(ready())"),
        ("#expect(make(\"a b\") <= 500)", "#expect(make(\"c\") <= 500); #expect(ready())"),
        ("#expect(make(.small) <= 500)", "#expect(make(.big) <= 500); #expect(ready())"),
        ("if fast { return }\n#expect(make(5) <= 500)", "#expect(make(600) <= 500)"),
        (
            "guard let made = first(5) else { return }\n#expect(made > 0)",
            "let made = try #require(first(600))\n#expect(made > 0)"
        ),
        ("if case .ok(let made) = first(5) { #expect(made > 0) }", "let made = first(600)\n#expect(made > 0)"),
        ("if count > 3 { #expect(make(5) <= 500) }", "if count > 300 { #expect(make(5) <= 500) }\n#expect(ready())"),
        ("if fast(3) { #expect(ready()) }\nif save(5) { log() }", "#expect(ready())\nif save(600) { log() }"),
        (
            "for size in 1...3 { #expect(make(size) >= 0) }",
            "for size in 7...9 { #expect(make(size) >= 0); #expect(ready()) }"
        ),
        (
            "await propertyCheck(count: 100, input: gen) { #expect($0 >= 0) }",
            "await propertyCheck(count: 10, input: gen) { #expect($0 >= 0); #expect(ready()) }"
        ),
        ("#expect(make(5) <= 500)", "#expect(make(600) <= 500); #expect((0...500).contains(make(600)))"),
        ("#expect(make(5) <= 500)", "#expect(make(600) <= 500); #expect(1...1000 ~= make(600))"),
        ("#expect(make(5) <= 500)", "for _ in 0..<10 { tick() }\n#expect(make(600) <= 500)\n#expect(ready())"),
        ("#expect(make(5) <= 500)", "for size in 600...700 { #expect(make(size) <= 500) }\n#expect(make(601) <= 500)"),
        (
            "let sizes = [5]\nfor size in sizes { #expect(make(size) <= 500) }",
            "let sizes = [-5]\nfor size in sizes { #expect(make(size) <= 500) }\n#expect(ready())"
        ),
        (
            "let sizes = [1, 2]\nfor size in sizes { #expect(make(size) <= 500) }",
            "let sizes = [1, 3]\nfor size in sizes { #expect(make(size) <= 500) }\n#expect(ready())"
        ),
        ("#expect((first() ?? 0) == 5)", "#expect((first() ?? 5) == 5); #expect(ready())"),
        (
            "#expect(login.error(5) <= 500)",
            "#expect(login.error(600) <= 500)\n#expect(ready())"
        ),
        (
            "#expect(printer.print(5) <= 500)",
            "#expect(printer.print(600) <= 500)\n#expect(ready())"
        ),
        (
            "#expect(cat.sleep(5) <= 500)",
            "#expect(cat.sleep(600) <= 500)\n#expect(ready())"
        ),
        (
            "store.record(named: \"a\")\n#expect(store.count > 0)",
            "store.record(named: \"b\")\n#expect(store.count > 0)\n#expect(ready())"
        ),
        (
            "#expect(waiter(timeout: 5) <= 500)",
            "#expect(waiter(timeout: 600) <= 500)\n#expect(ready())"
        ),
        (
            "precondition(make(5) > 0)\n#expect(ok())",
            "precondition(make(600) > 0)\n#expect(ok())\n#expect(ready())"
        ),
    ])
    func swapped(before: String, after: String) throws {
        let row = try Self.row(before, after)
        #expect(row.changeClass == .modifiedAssertive && row.direction == .changed)
        #expect(row.reasons.last == Self.swapped)
        #expect(row.reasons.count > 1)
    }

    @Test("Every value is still tried, or what went or changed is no input", arguments: [
        ("#expect(load(1) >= 0)", "#expect(load(1) >= 0); #expect(load(2) >= 0)"),
        (
            "#expect(make(5).low == 1)\n#expect(make(5).high == 9)",
            "let made = make(5)\n#expect(made.low == 1)\n#expect(made.high == 9)\n#expect(load(7))"
        ),
        ("#expect(make(5) <= 500)", "let size = 5\n#expect(make(size) <= 500)\n#expect(ready())"),
        ("#expect(make(5) <= 500)", "#expect(make(5) == 500)"),
        ("if count > 3 { #expect(make(5) <= 500) }", "#expect(make(5) <= 500)\n#expect(load(7))"),
        ("guard count > 3 else { return }\n#expect(make(5) <= 500)", "#expect(make(5) <= 500)"),
        ("withKnownIssue(\"bug 12\") { #expect(make(5) == 500) }", "#expect(make(5) == 500)\n#expect(load(7))"),
        ("#expect(make(5) == 500, \"old\")", "#expect(make(5) == 500, \"new\"); #expect(ready())"),
        ("let made = (try? load(7)) ?? 0\n#expect(made == 7)", "let made = try load(7)\n#expect(made == 7)"),
        (
            "for _ in 0..<3 { if make(5) == 5 { break } }\n#expect(make(5) >= 5)",
            "#expect(make(5) == 5)\n#expect(load(7))"
        ),
        (
            "while polls() < 10 { await Task.yield() }\n#expect(make(5) <= 500)",
            "await settle()\n#expect(make(5) == 500)"
        ),
        ("print(\"debug\")\n#expect(make(5) <= 500)", "print(\"value\")\n#expect(make(5) == 500)"),
        (
            "try await Task.sleep(for: .milliseconds(100))\n#expect(make(5) <= 500)",
            "try await Task.sleep(for: .milliseconds(200))\n#expect(make(5) == 500)"
        ),
        (
            "await confirmation(\"called\") { run($0) }\n#expect(make(5) <= 500)",
            "await confirmation(\"is called\") { run($0) }\n#expect(make(5) == 500)"
        ),
        (
            "for size in 1...3 { #expect(make(size) >= 0) }",
            "for size in 1...100 { #expect(make(size) >= 0); #expect(make(size) < 500) }"
        ),
        (
            "for size in 0..<3 { #expect(make(size) >= 0) }",
            "for size in 0...2 { #expect(make(size) >= 0) }\n#expect(ready())"
        ),
        ("#expect(make(.small) <= 500)", "let size = Size.small\n#expect(make(size) == 500)"),
        (
            "await propertyCheck(count: 100, input: gen) { #expect($0 >= 0) }",
            "await propertyCheck(count: 1000, input: gen) { #expect($0 >= 0); #expect(ready()) }"
        ),
        (
            "let sizes = [1, 2]\nfor size in sizes { #expect(make(size) <= 500) }",
            "let sizes = [1, 2, 3]\nfor size in sizes { #expect(make(size) <= 500) }\n#expect(ready())"
        ),
        (
            "let sizes = 1...3\nfor size in sizes { #expect(make(size) <= 500) }",
            "let sizes = 1...100\nfor size in sizes { #expect(make(size) <= 500) }\n#expect(ready())"
        ),
        (
            "for size in -3...3 { #expect(make(size) <= 500) }",
            "for size in -10...10 { #expect(make(size) <= 500) }\n#expect(ready())"
        ),
        (
            "#expect(make(5) <= 500)",
            "(1...9).forEach { #expect(make($0) <= 500) }\n#expect(make(7) <= 500)\n#expect(ready())"
        ),
        (
            "let made = (try? load(1)) ?? 0\n#expect(made > 0)",
            "let made = try load(1)\n#expect(made > 0)\n#expect(try load(2) > 0)"
        ),
        (
            "for attempt in 1...3 { if make(5) == 5 || attempt == 3 { break } }\n#expect(make(5) >= 5)",
            "#expect(make(5) == 5)\n#expect(make(6) == 6)"
        ),
        (
            "let why: Comment = \"bad\"\n#expect(make(5) <= 500, why)",
            "let why: Comment = \"wrong\"\n#expect(make(5) == 500, why)"
        ),
        (
            "let why = \"bad\"\n#expect(make(5) <= 500, \"\\(why)\")",
            "let why = \"wrong\"\n#expect(make(5) == 500, \"\\(why)\")"
        ),
        ("logger.info(\"starting\")\n#expect(make(5) <= 500)", "logger.info(\"begin\")\n#expect(make(5) == 500)"),
        (
            "await waitUntil(timeout: 1)\n#expect(make(5) <= 500)",
            "await waitUntil(timeout: 10)\n#expect(make(5) == 500)"
        ),
        (
            "precondition(ok(), \"bad\")\n#expect(make(5) <= 500)",
            "precondition(ok(), \"wrong\")\n#expect(make(5) <= 500)\n#expect(ready())"
        ),
        (
            "guard ok() else { fatalError(\"bad\") }\n#expect(make(5) <= 500)",
            "guard ok() else { fatalError(\"wrong\") }\n#expect(make(5) <= 500)\n#expect(ready())"
        ),
        (
            "let done = XCTestExpectation(description: \"one\")\nrun(done)\n#expect(make(5) <= 500)",
            "let done = XCTestExpectation(description: \"first\")\nrun(done)\n#expect(make(5) <= 500)\n#expect(ready())"
        ),
        (
            "try await ContinuousClock().sleep(for: .seconds(1))\n#expect(make(5) <= 500)",
            "try await ContinuousClock().sleep(for: .seconds(2))\n#expect(make(5) <= 500)\n#expect(ready())"
        ),
        (
            "Logger.network.info(\"start\")\n#expect(make(5) <= 500)",
            "Logger.network.info(\"begin\")\n#expect(make(5) <= 500)\n#expect(ready())"
        ),
    ])
    func kept(before: String, after: String) throws {
        let row = try Self.row(before, after)
        #expect(row.changeClass == .modifiedAssertive && row.direction == .stricter)
        #expect(!row.reasons.contains(Self.swapped))
    }

    @Test("A value that moved to `arguments:` is still tried, unless it was there before", arguments: [
        ("[1]", "make(5)", "[1, 5]", "make(size)", false), ("[1]", "make(5)", "[1, 6]", "make(size)", true),
        ("[1]", "make(-5)", "[1, -5]", "make(size)", false), ("[1]", "make(5)", "[1, -5]", "make(size)", true),
        ("[.big]", "make(Size.small)", "[.big, .small]", "make(size)", false),
        ("[\"a\"]", "make(\"b c\")", "[\"a\", \"b c\"]", "make(size)", false),
        ("-1...2", "make(-4)", "-5...2", "make(size)", false),
        ("1...2", "make(4)", "1...5", "make(size)", false), ("[1, 5]", "make(5)", "[1, 5]", "make(600)", true),
        ("1...9", "make(5)", "1...9", "make(600)", true),
    ])
    func arguments(old: String, before: String, new: String, after: String, isSwapped: Bool) throws {
        func file(_ cases: String, _ call: String, _ rest: String) -> String {
            "import Testing\n@Test(arguments: \(cases)) func caps(_ size: Size) {\n"
                + "run(size)\n#expect(\(call) <= 9)\n\(rest)\n}"
        }
        let result = RevisionPairFixture.classifyFile(
            Self.path, base: file(old, before, ""), head: file(new, after, "#expect(load(7))")
        )
        #expect(try #require(result.rows.first).reasons.contains(Self.swapped) == isSwapped)
    }

    @Test("A list that takes over what another local had is another input, without an added check")
    func listTakesOver() throws {
        let row = try Self.row(
            "let sizes = [1, 2]\nlet last = 3\nadd(sizes)\nadd(last)\n#expect(count() > 0)",
            "let sizes = [1, 2, 3]\nadd(sizes)\n#expect(count() > 0)"
        )
        #expect(row.changeClass == .modifiedInput)
    }
}
