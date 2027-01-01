import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D12 binding pairing, revised: one regression test per defect the pairing verifier found
/// (tuple indexes, nested closure parameters, literal values in subjects, interpolations in
/// subjects, binding kinds and reassignment in name pairing, callees, inlining without
/// parentheses, marked spellings, extracted expected literals).
@Suite("Local binding pairing regressions (D12)")
struct LocalBindingPairingRegressionTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    private static func expectChanged(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(base, head, sourceLocation: sourceLocation),
            .changed,
            sourceLocation: sourceLocation
        )
    }

    private static func expectStructural(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        #expect(try BodyFixture.compare(base, head, sourceLocation: sourceLocation) == structural,
                sourceLocation: sourceLocation)
    }

    @Test("Defect 1: a tuple index is a member name, not a literal, so switching elements is changed")
    func tupleIndex() throws {
        try Self.expectChanged("#expect(pair.0 < pair.1)", "#expect(pair.1 < pair.0)")
        try Self.expectChanged("#expect(pair.0 == pair.1)", "#expect(pair.0 == pair.0)")
        try Self.expectChanged("#expect(result.1)", "#expect(result.0)")
        try Self.expectChanged(
            "let pair = split(text)\n#expect(pair.0.isEmpty)",
            "let pair = split(text)\n#expect(pair.1.isEmpty)"
        )
        // Two locals of different tuple elements do not pair by definition.
        try Self.expectChanged(
            "let a = p.0\n#expect(a.isEmpty)",
            "let b = p.1\n#expect(b.isEmpty)"
        )
    }

    @Test("Defect 2: parameters of nested closures differ by depth; named and $0 of one closure are equal")
    func nestedClosureParameters() throws {
        try Self.expectChanged(
            "#expect(xs.allSatisfy { x in ys.contains { y in x == y } })",
            "#expect(xs.allSatisfy { x in ys.contains { y in y == y } })"
        )
        try Self.expectChanged(
            "#expect(xs.allSatisfy { x in ys.allSatisfy { y in x != y } })",
            "#expect(xs.allSatisfy { x in ys.allSatisfy { y in x != x } })"
        )
        try Self.expectChanged(
            "#expect(xs.allSatisfy { x in ys.contains { $0 == x } })",
            "#expect(xs.allSatisfy { x in ys.contains { $0 == $0 } })"
        )
        try Self.expectStructural(
            "#expect(xs.allSatisfy { x in ys.contains { y in x == y } })",
            "#expect(xs.allSatisfy { a in ys.contains { a == $0 } })"
        )
    }

    @Test("Defect 3: subjects keep literal values, so an oracle literal change is changed")
    func subjectLiterals() throws {
        try Self.expectChanged("#expect(false)", "#expect(true)")
        try Self.expectChanged(#"#expect(roles.contains("admin"))"#, #"#expect(roles.contains("guest"))"#)
        try Self.expectChanged(#"XCTAssertTrue(roles.contains("admin"))"#, #"XCTAssertTrue(roles.contains("guest"))"#)
        try Self.expectChanged("#expect(a.count >= b.count - 1)", "#expect(a.count >= b.count - 100)")
        try Self.expectChanged("#expect(isEnabled(.strict))", "#expect(isEnabled(.lenient))")
        // Assertions that differ only in subject literals no longer cancel: a changed one plus an
        // added one is changed, not stricter.
        try Self.expectChanged(
            #"#expect(roles.contains("admin"))"#,
            #"#expect(roles.contains("guest"))"# + "\n" + #"#expect(roles.contains("other"))"#
        )
        // Extracting a literal-bearing call still reads structural (the inline form keeps literals).
        try Self.expectStructural(
            #"#expect(fm.fileExists(atPath: "/tmp/x"))"#,
            #"let path = "/tmp/x""# + "\n" + #"#expect(fm.fileExists(atPath: path))"#
        )
    }

    @Test("Defect 4: an interpolation in a subject keeps its expression")
    func subjectInterpolation() throws {
        let locals = "let errors = r.errors\nlet warnings = r.warnings\n"
        try Self.expectChanged(
            locals + #"#expect(log.contains("\(errors)"))"#,
            locals + #"#expect(log.contains("\(warnings)"))"#
        )
        try Self.expectChanged(#"#expect(log.contains("\(user.name)"))"#, #"#expect(log.contains("\(user.id)"))"#)
        try Self.expectStructural(
            "let errors = r.errors\n" + #"#expect(log.contains("\(errors)"))"#,
            "let failures = r.errors\n" + #"#expect(log.contains("\(failures)"))"#
        )
    }

    @Test("Defect 5: a catch binding does not pair by name with a constructed local")
    func incompatibleKinds() throws {
        try Self.expectChanged(
            "do { try f() } catch let err { #expect(err.isFatal) }",
            "let err = makeErr()\ndo { try f() } catch { #expect(err.isFatal) }"
        )
        // Two catch bindings of one name still pair.
        try Self.expectStructural(
            "do { try f() } catch let err { #expect(err.isFatal) }",
            "do { try g() } catch let err { #expect(err.isFatal) }"
        )
    }

    @Test("Defect 6: a local reassigned on only one side does not pair by name")
    func reassignedOnOneSide() throws {
        try Self.expectChanged("let x = f()\n#expect(x.ok)", "var x = f()\nx = g()\n#expect(x.ok)")
        try Self.expectChanged("let x = make()\n#expect(x.ok)", "var x = make()\nmutate(&x)\n#expect(x.ok)")
        try Self.expectChanged(
            "if let x = opt { #expect(x.ok) }",
            "if var x = opt { x = fix(x); #expect(x.ok) }"
        )
        try Self.expectChanged(
            "let result = run()\nguard let result else { return }\n#expect(result.ok)",
            "var result = run()\nresult = rerun()\nguard let result else { return }\n#expect(result.ok)"
        )
        // Revised D12: a `var` with no mutation is a `let`, and a mutated binding pairs by name only
        // with an equal definition (initializer and mutations).
        try Self.expectChanged("var x = make()\n#expect(x.ok)", "var x = make()\nmutate(&x)\n#expect(x.ok)")
        try Self.expectChanged(
            "var total = start()\ntotal += 1\n#expect(total.isEven)",
            "var total = begin()\ntotal += 1\n#expect(total.isEven)"
        )
        try Self.expectStructural(
            "var total = start()\ntotal += 1\n#expect(total.isEven)",
            "var total = start()\ntotal += 1\n#expect(total.isEven)"
        )
    }

    @Test("Defect 7: a callee resolves to a local closure of that name in scope")
    func localClosureCallee() throws {
        try Self.expectChanged(
            "#expect(isValid(x))",
            "let isValid: (Int) -> Bool = { _ in stub }\n#expect(isValid(x))"
        )
        try Self.expectChanged(
            "#expect(isValid(x))",
            "let isValid: (Int) -> Bool = { _ in true }\n#expect(isValid(x))"
        )
        // A name in its own initializer is still not a use.
        try Self.expectStructural(
            "let function = try #require(function(\"countOf\"))\n#expect(function.isPublic)",
            "let countOf = try #require(function(\"countOf\"))\n#expect(countOf.isPublic)"
        )
    }

    @Test("Defect 8: an inlined local filling a whole operand or argument needs no parentheses")
    func inlineWithoutParentheses() throws {
        try Self.expectStructural("let sum = a + b\n#expect(sum > c)", "#expect(a + b > c)")
        try Self.expectStructural("let total = a + b\n#expect(total == c)", "#expect(a + b == c)")
        try Self.expectStructural("let sum = a + b\n#expect(f(sum))", "#expect(f(a + b))")
        try Self.expectStructural(
            "#expect(items.contains(base + offset))",
            "let expected = base + offset\n#expect(items.contains(expected))"
        )
        try Self.expectStructural("#expect(Set<Int>(xs).isEmpty)", "let unique = Set<Int>(xs)\n#expect(unique.isEmpty)")
        try Self.expectStructural("#expect(flag ? x : y)", "let pick = flag ? x : y\n#expect(pick)")
        try Self.expectStructural("#expect(clamp(-1).ok)", "let low = -1\n#expect(clamp(low).ok)")
        try Self.expectStructural(
            "#expect(a.count + 1 == b.count)",
            "let expected = a.count + 1\n#expect(expected == b.count)"
        )
        // Precedence still matters inside an operand.
        try Self.expectChanged("let d = a - b\n#expect(d * c > z)", "#expect(a - b * c > z)")
    }

    @Test("Defect 9: an unpaired local without a definition never equals a non-local name")
    func markedSpelling() throws {
        try Self.expectChanged("#expect(value.ok)", "var value = bad()\nvalue = worse()\n#expect(value.ok)")
        try Self.expectChanged("#expect(error.isTimeout)", "do { try run() } catch { #expect(error.isTimeout) }")
    }

    @Test("Defect 10: extracting an expected literal into a local is structural")
    func extractedExpectedLiteral() throws {
        try Self.expectStructural("#expect(x == 5)", "let expected = 5\n#expect(x == expected)")
        try Self.expectStructural(
            #"#expect(msg == "count: \(n)")"#,
            #"let expected = "count: \(n)""# + "\n#expect(msg == expected)"
        )
        try Self.expectStructural("#expect(5 < x)", "let low = 5\n#expect(low < x)")
        try Self.expectStructural(
            "XCTAssertEqual(level, Level.error)",
            "let expected = Level.error\nXCTAssertEqual(level, expected)"
        )
        // Revised D12: once `n` reads as an expected value, its initializer literal is not an
        // input, so the literal that `make(5)` passed is gone from the head's inputs.
        #expect(try BodyFixture.compare(
            "let xs = make(5)\n#expect(xs.count == 5)",
            "let n = 5\nlet xs = make(n)\n#expect(xs.count == n)"
        ) == BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"]))
        // A changed expected value behind the extracted local is still changed.
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(x == 5)", "let expected = 6\n#expect(x == expected)"),
            .changed,
            reasons: ["expected 5 → 6"]
        )
    }
}
