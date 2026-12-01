import RevidCore
import RevidSwiftProfile
import Testing

/// Findings 4, 5, 27 and 34: canonical orientation and expected literals, the subject as the
/// oracle when there is no expected literal, and member expressions as literals (D12, D13).
@Suite("Canonical assertion signatures (D12, D13)")
struct CanonicalAssertionTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    // MARK: Orientation (finding 4)

    @Test("Finding 4: swapping the operands of an inequality is a relation change")
    func swappedInequality() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(x < 5)", "#expect(5 < x)"),
            .changed,
            reasons: ["< → >"]
        )
        let locals = "let a = f()\nlet b = g()\n"
        BodyFixture.expectAssertive(
            try BodyFixture.compare(locals + "#expect(a < b)", locals + "#expect(b < a)"),
            .changed,
            reasons: ["condition changed"]
        )
    }

    @Test("Finding 4: XCTAssertGreaterThan with the literal first is mirrored")
    func swappedXCTOperands() throws {
        let comparison = SwiftBodyComparator().compare(
            base: try BodyFixture.xctest("XCTAssertGreaterThan(x, 5)"),
            head: try BodyFixture.xctest("XCTAssertGreaterThan(5, x)")
        )
        BodyFixture.expectAssertive(comparison, .changed, reasons: ["> → <"])
        // `5 > x` is the same check as `x < 5`.
        let fact = try BodyFixture.xctest("XCTAssertGreaterThan(5, x)").body.assertions.first
        #expect(fact?.relation == "<")
        #expect(fact?.expected == ["5"])
    }

    @Test("D12: a literal on the left of an ordering relation is mirrored; == is left alone")
    func mirroredForms() throws {
        let facts = try BodyFixture.facts("#expect(5 <= x)\n#expect(1 == y)\n#expect(1 < 2)")
        #expect(facts.assertions.map(\.relation) == [">=", "==", "<"])
        // Reorienting an unchanged check reads structural.
        #expect(try BodyFixture.compare("#expect(x > 5)", "#expect(5 < x)") == Self.structural)
    }

    // MARK: Canonical expected literals (finding 5)

    @Test(
        "Finding 5: formatting-only edits to expected literals are structural",
        arguments: [
            (#"#expect(names == ["a", "b"])"#, "#expect(names == [\n\"a\",\n\"b\",\n])"),
            ("#expect(n == 1000)", "#expect(n == 1_000)"),
            ("#expect(n == 255)", "#expect(n == 0xFF)"),
            (#"#expect(s == "a")"#, ##"#expect(s == #"a"#)"##),
            (#"#expect(s == "a\"b")"#, ##"#expect(s == #"a"b"#)"##),
            ("#expect(r == 0.01)", "#expect(r == 1e-2)"),
            (#"#expect(d == ["k": 1])"#, #"#expect(d == ["k": 1,])"#),
            ("XCTAssertEqual(n, 1000)", "XCTAssertEqual(n, 1_000)"),
        ]
    )
    func canonicalExpected(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.structural)
    }

    @Test("Finding 5: a changed value is still assertive")
    func changedValue() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(n == 1000)", "#expect(n == 1_001)"),
            .changed,
            reasons: ["expected 1000 → 1001"]
        )
    }

    @Test("D13: input literals are canonical too")
    func canonicalInputs() throws {
        let assertion = "\n#expect(v == 1)"
        #expect(try BodyFixture.compare("let v = f(1000, \"a\")" + assertion, "let v = f(1_000, #\"a\"#)" + assertion)
            == Self.structural)
    }

    // MARK: Subject as oracle and member literals (finding 27)

    @Test("Finding 27: rewriting a truth condition is assertive/changed")
    func truthConditionRewritten() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "#expect(issues.isEmpty)",
                "#expect(issues.contains { $0.ruleName == .forceUnwrap })"
            ),
            .changed,
            reasons: ["condition changed"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(issues.isEmpty)", #"#expect(issues.contains { $0.name == "isLoading" })"#),
            .changed
        )
    }

    @Test("Finding 27: renaming a local in a truth condition stays structural")
    func truthConditionRenamedLocal() throws {
        #expect(try BodyFixture.compare(
            "let list = make()\n#expect(list.isEmpty)",
            "let items = make()\n#expect(items.isEmpty)"
        ) == Self.structural)
        #expect(try BodyFixture.compare(
            "#expect(values.allSatisfy { value in value > 0 })",
            "#expect(values.allSatisfy { item in item > 0 })"
        ) == Self.structural)
    }

    @Test("Finding 27: Type.member is an expected literal, so changing it is assertive")
    func typeMemberExpected() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(state() == Status.ok)", "#expect(state() == Status.failed)"),
            .changed,
            reasons: ["expected Status . ok → Status . failed"]
        )
        let facts = try BodyFixture.facts(
            "#expect(a == Status.ok)\n#expect(b == Module.Kind.x)\n#expect(c == config.mode)"
        )
        #expect(facts.assertions.map(\.expected) == [["Status . ok"], ["Module . Kind . x"], []])
    }

    @Test("Finding 27: implicit-member and Type.member arguments are input literals")
    func memberInputs() throws {
        let assertion = "\n#expect(size == 1)"
        #expect(try BodyFixture.compare("let size = g(.small)" + assertion, "let size = g(.large)" + assertion)
            == BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"]))
        let facts = try BodyFixture.facts("let v = g(Size.small, .make(1), Issue.self)\nIssue.record(\"x\")")
        #expect(facts.inputLiterals == ["Size . small", "1", "Issue . self"])
    }

    // MARK: String concatenation (finding 34)

    @Test("Finding 34: a concatenated expected string is an expected literal; changing it is assertive")
    func concatenatedExpected() throws {
        let comparison = SwiftBodyComparator().compare(
            base: try BodyFixture.xctest(#"XCTAssertEqual(error?.message, "a " + "b.", text)"#),
            head: try BodyFixture.xctest(#"XCTAssertEqual(error?.message, "a " + "b, " + "c.", text)"#)
        )
        BodyFixture.expectAssertive(comparison, .changed, reasons: [#"expected " a b. " → " a b, c. ""#])
        #expect(try BodyFixture.facts(#"#expect(m == "a" + "b")"#).inputLiterals.isEmpty)
    }

    @Test("Finding 34: a concatenation equal to a single literal is structural")
    func concatenationIsOneLiteral() throws {
        #expect(try BodyFixture.compare(#"#expect(m == "ab")"#, #"#expect(m == "a" + "b")"#) == Self.structural)
        let assertion = "\n#expect(v == 1)"
        #expect(try BodyFixture.compare(#"let v = f("ab")"# + assertion, #"let v = f("a" + "b")"# + assertion)
            == Self.structural)
    }
}
