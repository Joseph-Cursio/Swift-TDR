import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D12 (#119): a comparison with a fixed value checks something else when what it compares is computed by another
/// function, or from another variable, that was there all along.
@Suite("What a compared value is computed from (D12)")
struct SubjectComparisonTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])
    private static let declared = OtherFunctionTests.both + """

    func inspect(_ s: String) -> [E] { [] }
    func audit(_ s: String) -> [E] { [] }
    struct Report { var errors: Int
    var warnings: Int
    static let small = 1, large = 2 }
    let opening = Ledger(), closing = Ledger()
    """
    /// Two locals that both versions use, whatever the assertion does.
    private static let locals = "let one = load(1)\nlet two = load(2)\nuse(one, two)\n"

    private static func compare(
        _ base: String, _ head: String, declaredAtHead: String? = nil
    ) throws -> BodyComparison {
        try OtherFunctionTests.compare(base, head, declared: declared, declaredAtHead: declaredAtHead)
    }

    @Test("Another function, member or variable that was there all along is changed", arguments: [
        ("validate(s).count > 0", "lint(s).count > 0", "lint instead of validate"),
        ("strict(validate(s)) == 1", "strict(lint(s)) == 1", "lint instead of validate"),
        ("report.errors == 0", "report.warnings == 0", "warnings instead of errors"),
        ("report.errors == nil", "report.warnings == nil", "warnings instead of errors"),
        ("total(opening) == 3", "total(closing) == 3", "closing instead of opening"),
        ("total(one) == 3", "total(two) == 3", "two instead of one"),
        ("one.total == 3", "two.total == 3", "two instead of one"),
        ("sum(one, two) == 3", "sum(two, one) == 3", "two, one instead of one, two"),
        ("total(opening) == 3", "lint(closing) == 3", "closing instead of opening"),
        // After `self.`, as a projected value, and as a value before a colon.
        ("total(opening) == 3", "total(self.closing) == 3", "closing instead of opening"),
        ("r.$errors.id == 1", "r.$warnings.id == 1", "warnings instead of errors"),
        ("total(c ? opening : 0) == 3", "total(c ? closing : 0) == 3", "closing instead of opening"),
        ("total([0: 1, opening: 1]) == 3", "total([0: 1, closing: 1]) == 3", "closing instead of opening"),
        ("sum(validate(s), inspect(s), opening) == 3", "sum(lint(s), audit(s), opening) == 3",
         "audit, lint instead of inspect, validate"),
    ])
    func anotherReferent(base: String, head: String, reason: String) throws {
        BodyFixture.expectAssertive(
            try Self.compare("\(Self.locals)#expect(\(base))", "\(Self.locals)#expect(\(head))"),
            .changed,
            reasons: ["compared value uses \(reason)"]
        )
        // Also as a comparison that a local holds.
        BodyFixture.expectAssertive(
            try Self.compare(
                "\(Self.locals)let ok = \(base)\n#expect(ok)", "\(Self.locals)let ok = \(head)\n#expect(ok)"
            ),
            .changed
        )
    }

    @Test("It is found where a local was extracted or inlined too", arguments: [
        ("let r = validate(s)\n#expect(r.n > 0)", "#expect(lint(s).n > 0)", "lint instead of validate"),
        ("#expect(validate(s).n > 0)", "let r = lint(s)\n#expect(r.n > 0)", "lint instead of validate"),
        ("let r = total(one)\n#expect(r == 3)", "#expect(total(two) == 3)", "two instead of one"),
        ("for x in xs { for y in ys { #expect(f(x) == y.n)\n#expect(f(x) == 1) } }",
         "for x in xs { for y in ys { #expect(f(x) == y.n)\n#expect(f(y) == 1) } }", "y instead of x"),
    ])
    func extracted(base: String, head: String, reason: String) throws {
        BodyFixture.expectAssertive(
            try Self.compare(Self.locals + base, Self.locals + head),
            .changed,
            reasons: ["compared value uses \(reason)"]
        )
    }

    @Test("A local that is computed from another variable is another value", arguments: [
        ("total(one)", "total(two)"), ("total(opening)", "total(closing)"),
    ])
    func localOfAnotherVariable(base: String, head: String) throws {
        for (check, reason) in [
            ("#expect(r == 3)", "compared local has another value"), ("#expect(r.isEmpty)", "condition changed"),
        ] {
            BodyFixture.expectAssertive(
                try Self.compare(
                    "\(Self.locals)let r = \(base)\n\(check)", "\(Self.locals)let r = \(head)\n\(check)"
                ),
                .changed,
                reasons: [reason]
            )
        }
        #expect(try Self.compare(
            "\(Self.locals)let r = \(base)\nlog(r)\n#expect(ok)", "\(Self.locals)let r = \(head)\nlog(r)\n#expect(ok)"
        ) == Self.structural)
    }

    @Test("The same check written another way is structural", arguments: [
        // Renamed, extracted, inlined.
        ("let a = load()\n#expect(total(a) == 3)", "let b = load()\n#expect(total(b) == 3)"),
        ("let r = total(one)\n#expect(r == 3)", "#expect(total(one) == 3)"),
        // Two locals with one value.
        ("let a = book.first\nlet b = book.first\nuse(a, b)\n#expect(total(a) == 3)",
         "let a = book.first\nlet b = book.first\nuse(a, b)\n#expect(total(b) == 3)"),
        ("let all = load()\nlet kept = try #require(all)\nuse(all, kept)\n#expect(all.n == 3)",
         "let all = load()\nlet kept = try #require(all)\nuse(all, kept)\n#expect(kept.n == 3)"),
        ("let all = load()\nlet kept = try XCTUnwrap(all, \"none\")\nuse(all, kept)\n#expect(all.n == 3)",
         "let all = load()\nlet kept = try XCTUnwrap(all, \"none\")\nuse(all, kept)\n#expect(kept.n == 3)"),
        ("let all = load()\nlet a = all.first\nlet b = try #require(all.first)\nuse(a, b)\n#expect(total(a) == 3)",
         "let all = load()\nlet a = all.first\nlet b = try #require(all.first)\nuse(a, b)\n#expect(total(b) == 3)"),
        ("let all = load()\nlet kept = all!\nuse(all, kept)\n#expect(all.n == 3)",
         "let all = load()\nlet kept = all!\nuse(all, kept)\n#expect(kept.n == 3)"),
        ("let all = load()\nlet kept = all\nuse(all, kept)\n#expect(all.n == 3)",
         "let all = load()\nlet kept = all\nuse(all, kept)\n#expect(kept.n == 3)"),
        // In another order, also when each is written another way.
        ("#expect(r.errors == 0)\n#expect(r.warnings == 0)", "#expect(r.warnings == 0)\n#expect(r.errors == 0)"),
        ("#expect(r.errors == 0)\n#expect(r.warnings == 0)", "#expect((r).warnings == 0)\n#expect((r).errors == 0)"),
        // Every local renamed, and the first one gone.
        ("let a = R()\nlet b = R()\nlet c = R()\nuse(a)\n#expect(b.errors == 1)\n#expect(c.errors == 2)",
         "let x = R()\nlet y = R()\n#expect(x.errors == 1)\n#expect(y.errors == 2)"),
        // What a nested function calls is its own.
        ("func g() -> Int { validate(s).n }\n#expect(g() == 2)", "func g() -> Int { lint(s).n }\n#expect((g()) == 2)"),
        // A call only added or dropped, and a name that the package doesn't declare.
        ("#expect(validate(s).n == 1)", "#expect(lint(validate(s)).n == 1)"),
        ("#expect(list.first == 1)", "#expect(list.last == 1)"),
        // The names are new to the test.
        ("#expect(total(s) == 1)", "let t = copy(s)\n#expect(total(t) == 1)"),
    ])
    func sameCheck(base: String, head: String) throws {
        #expect(try Self.compare(Self.locals + base, Self.locals + head) == Self.structural)
        #expect(try Self.compare(Self.locals + head, Self.locals + base) == Self.structural)
    }

    @Test("A variable that changed is found beside one that is the same value, and each call gives another one")
    func sameAndOther() throws {
        let bindings = "let a = gen.next()\nlet b = gen.next()\nlet kept = a\nuse(a, b, kept)\n"
            + "let c = gen.next { 1 }\nlet d = gen.next { 1 }\nuse(c, d)\n\(Self.locals)"
        for (base, head, reason) in [
            ("sum(one, a)", "sum(two, kept)", "two instead of one"), ("total(a)", "total(b)", "b instead of a"),
            ("total(c)", "total(d)", "d instead of c"),
        ] {
            BodyFixture.expectAssertive(
                try Self.compare("\(bindings)#expect(\(base) == 3)", "\(bindings)#expect(\(head) == 3)"),
                .changed,
                reasons: ["compared value uses \(reason)"]
            )
        }
    }

    @Test("A local read after other mutations is still that local")
    func sameLocal() throws {
        let base = "var n = load(1)\n#expect(total(n) == 3)\nn.add(4)\n#expect(n.ok)"
        let head = "var n = load(2)\nn.add(4)\n#expect(total(n) == 3)\n#expect(n.ok)"
        #expect(try Self.compare(base, head).kind == .input)
        // One that kept the value it had before is another.
        let kept = "var n = load(1)\nlet old = n\nn.add(2)\nuse(n, old)\n"
        #expect(try Self.compare("\(kept)#expect(f(n) == 1)", "\(kept)#expect(f(old) == 1)").direction == .changed)
    }

    @Test("A method of the suite's superclass is another function, wherever that class is")
    func superclassMethod() throws {
        let superclass = "open class Base: XCTestCase { public func open(_ s: String) -> [E] { [] }\n"
            + "public func closed(_ s: String) -> [E] { [] } }"
        #expect(try OtherFunctionTests.compare(
            "let r = self.open(s)\n#expect(r.isEmpty)",
            "let r = self.closed(s)\n#expect(r.isEmpty)",
            declared: superclass
        ).direction == .changed)
    }

    @Test("A check that may have moved into a helper beside a weaker one is not known to be looser")
    func movedBesideWeaker() throws {
        let comparison = try Self.compare("#expect(r == 150)", "checkPrice(r, 150)\n#expect(r >= 150)")
        #expect(comparison.direction == .unknown)
        #expect(comparison.movedInto == ["checkPrice"])
    }

    @Test("Another order never turns a check into another one", arguments: [
        // Each is one that the rest could stand for, as the package doesn't declare `first`.
        (["list.first == 1", "validate(s).n == 1"], ["validate(s).sorted().n == 1", "list.first == 1"]),
        (["r.errors == 0", "r.first == 0", "r.warnings == 0"],
         ["(r).first == 0", "(r).warnings == 0", "(r).errors == 0"]),
    ])
    func order(base: [String], head: [String]) throws {
        func body(_ checks: [String]) -> String { checks.map { "#expect(\($0))" }.joined(separator: "\n") }
        for (old, new) in [(base, head), (base, head.reversed()), (base.reversed(), head)] {
            #expect(try Self.compare(body(old), body(new)) == Self.structural)
            #expect(try Self.compare(body(new), body(old)) == Self.structural)
        }
    }

    @Test("A check that only got stricter is paired with itself, whatever is added before it", arguments: [
        ("#expect(r.errors >= 1)", "#expect(r.warnings == 1)\n#expect(r.errors == 1)"),
        ("#expect(r.errors == 1)", "#expect(r.warnings == 1)\ntry #require(r.errors == 1)"),
        ("#expect(r.errors >= 1)\n#expect(r.warnings >= 1)", "#expect(r.warnings == 1)\n#expect(r.errors == 1)"),
        ("#expect(one.n >= 1)", "#expect(two.n == 1)\n#expect(one.n == 1)"),
        ("#expect(one.n >= 1)", "#expect(one.n <= 9)\n#expect(one.n == 1)"),
        // A new block that uses the name of the others, with another call in each.
        ("do { let r = find(1)\n#expect(r.n == 1) }\ndo { let r = find(2)\n#expect(r.n == 2) }",
         "do { let r = seek(0)\n#expect(r.n == 0) }\ndo { let r = seek(1)\n#expect(r.n == 1) }\n"
            + "do { let r = seek(2)\n#expect(r.n == 2) }"),
    ])
    func tightened(base: String, head: String) throws {
        #expect(try Self.compare(Self.locals + base, Self.locals + head).direction == .stricter)
    }

    @Test("A swapped check is named as such beside another one that is new")
    func swappedBesideNew() throws {
        BodyFixture.expectAssertive(
            try Self.compare("#expect(validate(s).n == 1)", "#expect(list.n == 5)\n#expect(lint(s).n == 1)"),
            .changed,
            reasons: ["compared value uses lint instead of validate", "assertion added: #expect =="]
        )
    }

    @Test("Many like checks are compared in a moment")
    func many() throws {
        func body(_ function: String) -> String {
            (0..<150).map { "let v\($0) = load(\($0))\n#expect(\(function)(v\($0)).n == 1)" }.joined(separator: "\n")
        }
        let start = ContinuousClock.now
        #expect(try Self.compare(body("validate"), body("lint")).direction == .changed)
        #expect(ContinuousClock.now - start < .seconds(60))
    }

    @Test("A renamed function, property or global is structural")
    func renamed() throws {
        let head = Self.declared
            .replacingOccurrences(of: "validate", with: "examine")
            .replacingOccurrences(of: "errors", with: "problems")
            .replacingOccurrences(of: "opening", with: "first")
        for (old, new) in [
            ("validate(s).n == 1", "examine(s).n == 1"), ("r.errors == 1", "r.problems == 1"),
            ("total(opening) == 1", "total(first) == 1"),
        ] {
            #expect(try Self.compare("#expect(\(old))", "#expect(\(new))", declaredAtHead: head) == Self.structural)
        }
    }

    @Test("Another literal is another input, whatever else is declared", arguments: [
        ("total(\"opening\") == 3", "total(\"closing\") == 3"),
        ("total(Report.small) == 3", "total(Report.large) == 3"),
        ("total(.small) == 3", "total(.large) == 3"),
    ])
    func literalInput(base: String, head: String) throws {
        #expect(try Self.compare("#expect(\(base))", "#expect(\(head))").kind == .input)
    }

    @Test("A value computed from much other code has a reason without the names")
    func manyNames() throws {
        let functions = ["a", "b", "c", "d", "e", "f"].map { "func \($0)1(_ s: Int) -> Int { s }" }
        BodyFixture.expectAssertive(
            try OtherFunctionTests.compare(
                "#expect(a1(b1(c1(s))) == 1)",
                "#expect(d1(e1(f1(s))) == 1)",
                declared: functions.joined(separator: "\n")
            ),
            .changed,
            reasons: ["compared value comes from other code"]
        )
    }

    @Test("A check replaced by another one of the same form is changed, not only dropped or stricter")
    func replaced() throws {
        BodyFixture.expectAssertive(
            try Self.compare(
                "#expect(r.errors == 0)\n#expect(r.warnings == 0)", "#expect(r.warnings == 0)\n#expect(r.warnings == 0)"
            ),
            .changed,
            reasons: ["compared value uses warnings instead of errors"]
        )
        BodyFixture.expectAssertive(
            try Self.compare("#expect(validate(s).count >= 1)", "#expect(lint(s).count == 1)"),
            .changed,
            reasons: [">= → ==", "compared value uses lint instead of validate"]
        )
        // One that is looser stays so, and one that is changed needs no second reason.
        BodyFixture.expectAssertive(
            try Self.compare("#expect(validate(s).count == 1)", "#expect(lint(s).count >= 1)"),
            .looser,
            reasons: ["== → >="]
        )
        BodyFixture.expectAssertive(
            try Self.compare("#expect(validate(s).count == 1)", "#expect(lint(s).count == 2)"),
            .changed,
            reasons: ["expected 1 → 2"]
        )
    }
}
