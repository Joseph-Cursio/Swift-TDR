import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// E149 (#110): an edit of a parameterised test's parameters.
@Suite("E149: changed parameters")
struct ParametersEditTests {
    private static let path = "Tests/AppTests/TotalTests.swift"

    private static func row(
        _ base: (list: String, body: String), _ head: (list: String, body: String), arguments: String = "[(1, 2)]"
    ) throws -> ClassifiedRow {
        func file(_ test: (list: String, body: String)) -> String {
            "import Testing\n@Test(arguments: \(arguments)) func adds(\(test.list)) { \(test.body) }"
        }
        let result = RevisionPairFixture.classifyFile(path, base: file(base), head: file(head))
        #expect(result.rows.count == 1)
        return try #require(result.rows.first)
    }

    @Test("The values mean something else", arguments: [
        ("a: Int, b: Int", "b: Int, a: Int", "(a: Int, b: Int) → (b: Int, a: Int)"),
        ("_ a: Int, _ b: Int", "_ b: Int, _ a: Int", "(a: Int, b: Int) → (b: Int, a: Int)"),
        ("a: Int, b: Int", "a: Double, b: Int", "(a: Int, b: Int) → (a: Double, b: Int)"),
        ("a: Int, b: Int", "a: Int, c: Int", "(a: Int, b: Int) → (a: Int, c: Int)"),
    ])
    func edited(before: String, after: String, lists: String) throws {
        let body = "#expect(total([a, b]) >= a)"
        let row = try Self.row((before, body), (after, body))
        #expect(row.changeClass == .modifiedInput && row.direction == nil)
        #expect(row.reasons == ["parameters changed: \(lists)"])
    }

    @Test("Another argument label, or a name that nothing uses", arguments: [
        ("a: Int, b: Int", "first a: Int, second b: Int", "#expect(total([a, b]) >= a)"),
        ("a: Int, b: Int", "a: Int, other: Int", "#expect(total([a]) >= a)"),
        ("a: Int, b: Int", "a: Int, other: Int", "#expect(total([a]).b >= a)"),
        ("a: Int, b: Int", "a: Int, other: Int", "#expect(total([a]).map(\\.b) >= a)"),
    ])
    func harmless(before: String, after: String, body: String) throws {
        #expect(try Self.row((before, body), (after, body)).changeClass == .unchanged)
    }

    @Test("Parameters that are renamed with their uses are the same, also when they take each other's names")
    func renamed() throws {
        let base = (list: "_ a: Int, _ b: Int", body: "#expect(total([a, b]) >= 0)")
        for (list, body) in [
            ("_ x: Int, _ y: Int", "#expect(total([x, y]) >= 0)"),
            ("_ b: Int, _ a: Int", "#expect(total([b, a]) >= 0)"),
        ] {
            let row = try Self.row(base, (list, body))
            #expect(row.changeClass == .modifiedStructural && row.reasons.isEmpty)
        }
    }

    @Test("What a renamed parameter is compared with is renamed too", arguments: [
        ("_ input: Int, _ wanted: Int", "#expect(total(input) == wanted)", "#expect(total(value) == result)"),
        ("_ input: Int, _ wanted: Int", "#expect(isFine(input, wanted))", "#expect(isFine(value, result))"),
        (
            "_ input: Int, _ wanted: Int", "let make = { [input] in input - wanted }; #expect(make() > 0)",
            "let make = { [value] in value - result }; #expect(make() > 0)"
        ),
    ])
    func renamedInAssertion(list: String, before: String, after: String) throws {
        let row = try Self.row((list, before), ("_ value: Int, _ result: Int", after))
        #expect(row.changeClass == .modifiedStructural && row.reasons.isEmpty)
    }

    @Test("A local that has the new name of a parameter isn't that parameter", arguments: [
        ("let value = 1; #expect(total(input) == wanted)", "let value = 1; #expect(total(value) == wanted)"),
        ("for value in [1] { #expect(isFine(input), wanted) }", "for value in [1] { #expect(isFine(value), wanted) }"),
        (
            "#expect([1, 2].allSatisfy { value in total(input) > wanted })",
            "#expect([1, 2].allSatisfy { value in total(value) > wanted })"
        ),
    ])
    func shadowed(before: String, after: String) throws {
        let row = try Self.row(("_ input: Int, _ wanted: Int", before), ("_ value: Int, _ wanted: Int", after))
        #expect(row.changeClass == .modifiedAssertive && row.direction == .changed)
    }

    @Test("Nor is the error that a `catch` gives")
    func shadowedByError() throws {
        let body = { (name: String) in "do { try run() } catch { #expect(isKnown(\(name), other)) }" }
        let row = try Self.row(
            ("_ code: Int, _ other: Int", body("code")),
            ("_ error: Int, _ other: Int", body("error"))
        )
        #expect(row.changeClass == .modifiedAssertive)
    }

    @Test("Where the body declares a parameter's name again, a use may mean that", arguments: [
        (
            "let input = lower(input)\nif let input = parse(input) { #expect(ok(input, wanted)) }",
            "let low = lower(value)\nif let parsed = parse(value) { #expect(ok(parsed, wanted)) }"
        ),
        (
            "let input = conv(input)\nif var input { input += 1\n#expect(input == wanted) }",
            "let low = conv(value)\nif var value { value += 1\n#expect(value == wanted) }"
        ),
        (
            "let input = twice(input)\nfunc top(_ size: Int = input) -> Int { size }\n#expect(top() == wanted)",
            "let low = twice(value)\nfunc best(_ size: Int = value) -> Int { size }\n#expect(best() == wanted)"
        ),
        (
            "struct Box { let input = 1; let value = 9; func top() -> Int { input } }\n#expect(Box().top() == input)",
            "struct Box { let input = 1; let value = 9; func top() -> Int { value } }\n#expect(Box().top() == value)"
        ),
    ])
    func declaredAgain(before: String, after: String) throws {
        let row = try Self.row(("_ input: Int, _ wanted: Int", before), ("_ value: Int, _ wanted: Int", after))
        #expect(row.changeClass == .modifiedAssertive)
    }

    @Test("A parameter that `if let` unwraps can be renamed")
    func unwrapped() throws {
        let row = try Self.row(
            ("_ a: Int?, _ b: Int", "if let a { #expect(total(a) == b) }"),
            ("_ size: Int?, _ b: Int", "if let size { #expect(total(size) == b) }")
        )
        #expect(row.changeClass == .modifiedStructural)
    }

    @Test("An added case beside a list that says the same reads as it does beside the same list")
    func addedCase() throws {
        func file(_ type: String, _ cases: String) -> String {
            "import Testing\n@Test(arguments: [\(cases)]) func takes(_ item: \(type)) { #expect(ok(item)) }"
        }
        let result = RevisionPairFixture.classifyFile(
            Self.path, base: file("Item", "one"), head: file("any Item", "one, two")
        )
        let row = try #require(result.rows.first)
        #expect(row.direction == .stricter && row.reasons == ["cases added"])
    }

    @Test("A test that compares another parameter than it did isn't the same")
    func otherParameter() throws {
        let row = try Self.row(
            ("_ input: Int, _ wanted: Int", "#expect(total(input) == wanted)"),
            ("_ value: Int, _ result: Int", "#expect(total(value) == value)")
        )
        #expect(row.changeClass == .modifiedAssertive)
    }

    @Test("What can't change a value isn't compared, and the reason writes the types as the source does")
    func types() throws {
        func row(_ old: String, _ new: String) throws -> ClassifiedRow {
            try Self.row(("_ a: \(old)", "#expect(ok(a))"), ("_ a: \(new)", "#expect(ok(a))"), arguments: "values")
        }
        for (old, new) in [
            ("() -> Int", "@Sendable () -> Int"), ("Item", "sending Item"), ("Item", "any Item"),
            ("Item?", "(any Item)?"),
            ("@escaping (Int) -> Int", "@Sendable (Int) -> Int"),
        ] {
            #expect(try row(old, new).changeClass == .unchanged)
        }
        for type in ["Int?", "[Set<Int>]", "Result<Int, any Error>", "@Sendable (Int) -> Int", "some Collection<Int>"] {
            #expect(try row("Bool", type).reasons == ["parameters changed: (a: Bool) → (a: \(type))"])
        }
    }

    @Test("Overloads with one body are told apart by their parameters")
    func overloads() {
        func file(_ types: [String]) -> String {
            let tests = types.map { "@Test(arguments: [1, 2]) func accepts(_ size: \($0)) { #expect(ok(size)) }" }
            return "import Testing\n" + tests.joined(separator: "\n")
        }
        func classes(_ base: [String], _ head: [String]) -> [ChangeClass] {
            RevisionPairFixture.classifyFile(Self.path, base: file(base), head: file(head)).rows.map(\.changeClass)
        }
        #expect(classes(["Int", "Int64"], ["Int64", "Int"]) == [.unchanged, .unchanged])
        #expect(classes(["One", "Two"], ["any Two", "any One"]) == [.unchanged, .unchanged])
        #expect(classes(["Int", "Int64"], ["UInt8", "Int", "Int64"]).count { $0 == .unchanged } == 2)
    }

    @Test("A type that is renamed is the same type; one that gives way to another isn't")
    func renamedType() throws {
        func file(_ type: String, _ declared: [String]) -> String {
            let types = declared.map { "struct \($0) { var size: Int }\n" }.joined()
            return "import Testing\n\(types)@Test(arguments: rows) func maps(_ row: \(type)) { #expect(ok(row.size)) }"
        }
        func reasons(_ head: String) throws -> [String] {
            let result = RevisionPairFixture.classify(
                base: [Self.path: file("Row", ["Row"])], head: [Self.path: head], readsDeclarations: true
            )
            return try #require(result.rows.first).reasons
        }
        #expect(try reasons(file("Case", ["Case"])).isEmpty)
        #expect(try reasons(file("Case", ["Row", "Case"])) == ["parameters changed: (row: Row) → (row: Case)"])
    }

    @Test("Beside an added check the edit isn't only stricter")
    func besideAddedCheck() throws {
        let body = "#expect(total([a, b]) >= 0)"
        let row = try Self.row(("_ a: Int, _ b: Int", body), ("_ b: Int, _ a: Int", body + "; #expect(ready())"))
        #expect(row.changeClass == .modifiedAssertive && row.direction == .changed)
        #expect(row.reasons == ["assertion added: #expect", "parameters changed: (a: Int, b: Int) → (b: Int, a: Int)"])
    }

    @Test("Added cases don't make such an edit stricter")
    func besideAddedCases() throws {
        let body = "#expect(total([a, b]) >= a)"
        func file(_ list: String, _ cases: String) -> String {
            "import Testing\n@Test(arguments: [\(cases)]) func adds(\(list)) { \(body) }"
        }
        let result = RevisionPairFixture.classifyFile(
            Self.path, base: file("_ a: Int, _ b: Int", "(1, 2)"), head: file("_ b: Int, _ a: Int", "(1, 2), (3, 4)")
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .modifiedInput && row.direction == nil)
        #expect(row.reasons.contains { $0.hasPrefix("parameters changed") })
    }
}
