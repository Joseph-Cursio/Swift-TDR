import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Assertion normalisation (SW-16, D12)")
struct AssertionExtractionTests {
    private func onlyAssertion(
        _ body: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> AssertionFact {
        let facts = try BodyFixture.facts(body, sourceLocation: sourceLocation)
        try #require(facts.assertions.count == 1, sourceLocation: sourceLocation)
        return try #require(facts.assertions.first, sourceLocation: sourceLocation)
    }

    private func onlyXCTAssertion(
        _ body: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> AssertionFact {
        let facts = try BodyFixture.xctest(body, sourceLocation: sourceLocation).body
        try #require(facts.assertions.count == 1, sourceLocation: sourceLocation)
        return try #require(facts.assertions.first, sourceLocation: sourceLocation)
    }

    // MARK: Swift Testing

    @Test("#expect with an infix comparison: operator, literal expected, subject")
    func expectComparison() throws {
        let fact = try onlyAssertion("#expect(total(of: items) == 3)")
        #expect(fact.kind == "#expect")
        #expect(fact.strength == .expect)
        #expect(fact.relation == "==")
        #expect(fact.expected == ["3"])
        #expect(fact.subject == "total ( of : items )")
        #expect(fact.tolerance == nil)
        #expect(!fact.isConditional)
        #expect(!fact.isSwallowed)
    }

    @Test(
        "Every comparison operator is a relation",
        arguments: ["==", "!=", "<", "<=", ">", ">=", "===", "!=="]
    )
    func comparisonOperators(relation: String) throws {
        let fact = try onlyAssertion("#expect(value \(relation) 1)")
        #expect(fact.relation == relation)
        #expect(fact.expected == ["1"])
    }

    @Test("#require is strength require; both non-literal operands go to the subject")
    func requireComparison() throws {
        let fact = try onlyAssertion("try #require(actual == expected)")
        #expect(fact.kind == "#require")
        #expect(fact.strength == .require)
        #expect(fact.relation == "==")
        #expect(fact.expected.isEmpty)
        #expect(fact.subject == "actual , expected")
    }

    @Test("Literal operands: negative numbers, strings, nil, arrays, dictionaries and implicit members")
    func literalOperands() throws {
        let facts = try BodyFixture.facts("""
        #expect(a == -1)
        #expect(b == "text")
        #expect(c == nil)
        #expect(d == [1, 2])
        #expect(e == ["k": 1])
        #expect(f == .ready)
        #expect(g == true)
        #expect(h == 0.5)
        #expect(i == [x])
        """)
        #expect(facts.assertions.map(\.expected) == [
            ["- 1"], ["\" text \""], ["nil"], ["[ 1 , 2 ]"], ["[ \" k \" : 1 ]"], [". ready"], ["true"], ["0.5"], [],
        ])
        #expect(facts.assertions.last?.subject == "i , [ x ]")
    }

    @Test("A prefix ! is relation false; a non-comparison condition is truth")
    func falseAndTruth() throws {
        let facts = try BodyFixture.facts("""
        #expect(!ledger.isEmpty)
        #expect(ledger.isBalanced)
        #expect(a == 1 && b == 2)
        #expect(flag ? x : y)
        """)
        #expect(facts.assertions.map(\.relation) == ["false", "truth", "truth", "truth"])
        #expect(facts.assertions[0].subject == "ledger . isEmpty")
        #expect(facts.assertions[1].subject == "ledger . isBalanced")
        #expect(facts.assertions[2].expected.isEmpty)
    }

    @Test("try and await around the comparison do not hide it")
    func effectsAroundComparison() throws {
        let facts = try BodyFixture.facts("""
        #expect(try parse("1") == 1)
        #expect(await load() == 2)
        """)
        #expect(facts.assertions.map(\.relation) == ["==", "=="])
        #expect(facts.assertions.map(\.expected) == [["1"], ["2"]])
    }

    @Test("Message and sourceLocation: arguments are excluded from the fact")
    func messagesExcluded() throws {
        let plain = try onlyAssertion("#expect(x == 1)")
        let withMessage = try onlyAssertion(#"#expect(x == 1, "x is one", sourceLocation: here)"#)
        #expect(plain == withMessage)
    }

    @Test("#expect(throws:) expects the error type; Never.self is no-throw")
    func expectThrows() throws {
        let facts = try BodyFixture.facts("""
        #expect(throws: ParseError.self) { try parse("x") }
        #expect(throws: Never.self) { try parse("1") }
        try #require(throws: ParseError.empty, "message") { try parse("") }
        """)
        #expect(facts.assertions.map(\.relation) == ["throws", "no-throw", "throws"])
        #expect(facts.assertions.map(\.expected) == [["ParseError . self"], [], ["ParseError . empty"]])
        #expect(facts.assertions.map(\.strength) == [.expect, .expect, .require])
        // D12: the subject is canonical, literal values kept; `try` inside an assertion's own
        // arguments is left out.
        #expect(facts.assertions[0].subject == #"{ parse ( " x " ) }"#)
    }

    @Test("Issue.record is a fail assertion whose arguments are messages")
    func issueRecord() throws {
        let fact = try onlyAssertion(#"Issue.record("unexpected")"#)
        #expect(fact.kind == "Issue.record")
        #expect(fact.relation == "fail")
        #expect(try BodyFixture.facts(#"Issue.record("unexpected")"#).inputLiterals.isEmpty)
    }

    // MARK: XCTest

    @Test(
        "XCTest forms map to relations",
        arguments: [
            ("XCTAssert(x)", "truth"),
            ("XCTAssertTrue(x)", "truth"),
            ("XCTAssertFalse(x)", "false"),
            ("XCTAssertEqual(x, 1)", "=="),
            ("XCTAssertNotEqual(x, 1)", "!="),
            ("XCTAssertGreaterThan(x, 1)", ">"),
            ("XCTAssertGreaterThanOrEqual(x, 1)", ">="),
            ("XCTAssertLessThan(x, 1)", "<"),
            ("XCTAssertLessThanOrEqual(x, 1)", "<="),
            ("XCTAssertNil(x)", "nil"),
            ("XCTAssertNotNil(x)", "not-nil"),
            ("XCTAssertIdentical(x, y)", "identical"),
            ("XCTAssertNotIdentical(x, y)", "not-identical"),
            ("XCTAssertThrowsError(try f())", "throws"),
            ("XCTAssertNoThrow(try f())", "no-throw"),
            ("XCTFail()", "fail"),
        ]
    )
    func xctestRelations(call: String, relation: String) throws {
        let fact = try onlyXCTAssertion(call)
        #expect(fact.relation == relation)
        #expect(fact.strength == .expect)
        #expect(fact.kind == String(call.prefix { $0 != "(" }))
    }

    @Test("XCTUnwrap is a require-strength not-nil assertion")
    func xctUnwrap() throws {
        let fact = try onlyXCTAssertion("let value = try XCTUnwrap(optional)")
        #expect(fact.strength == .require)
        #expect(fact.relation == "not-nil")
        #expect(fact.subject == "optional")
    }

    @Test("XCTAssertEqual: two operands, accuracy is the tolerance, the rest are messages")
    func xctEqualOperands() throws {
        let fact = try onlyXCTAssertion(#"XCTAssertEqual(ratio, 0.5, accuracy: 0.01, "ratio", file: f, line: 3)"#)
        #expect(fact.relation == "==")
        #expect(fact.expected == ["0.5"])
        #expect(fact.subject == "ratio")
        #expect(fact.tolerance == "0.01")
        let facts = try BodyFixture.xctest(#"XCTAssertEqual(ratio, 0.5, accuracy: 0.01, "ratio", file: f, line: 3)"#)
        #expect(facts.body.inputLiterals.isEmpty)
    }

    @Test("XCTAssertTrue on a comparison reads the comparison, like #expect")
    func xctTrueComparison() throws {
        let fact = try onlyXCTAssertion("XCTAssertTrue(count <= 3)")
        #expect(fact.relation == "<=")
        #expect(fact.expected == ["3"])
    }

    // MARK: Opaque (D12)

    @Test("Unrecognised assert/expect/verify/check calls are opaque with their full text")
    func opaqueAssertions() throws {
        let facts = try BodyFixture.facts("""
        assertSnapshot(of: view, as: .image)
        expectNoDifference(a, b)
        mock.verifyCalled(times: 2)
        checkInvariants()
        #expectEventually(x)
        XCTAssertNoDifference(a, b)
        """)
        #expect(facts.assertions.map(\.relation) == Array(repeating: "opaque", count: 6))
        #expect(facts.assertions.map(\.kind) == [
            "assertSnapshot", "expectNoDifference", "verifyCalled", "checkInvariants", "#expectEventually",
            "XCTAssertNoDifference",
        ])
        #expect(facts.assertions[0].subject == "assertSnapshot ( of : view , as : . image )")
        // D13: every argument of an opaque assertion is excluded from input literals.
        #expect(facts.inputLiterals.isEmpty)
    }

    @Test("An assertion-like call used as a value inside another assertion is its subject, not an assertion")
    func nestedOpaqueIsSubject() throws {
        let facts = try BodyFixture.facts("""
        #expect(verifySignature(data))
        XCTAssertTrue(checkSum(bytes) == 7)
        #expect(throws: Never.self) { checkInvariants() }
        """)
        #expect(facts.assertions.map(\.kind) == ["#expect", "XCTAssertTrue", "#expect", "checkInvariants"])
    }

    @Test("Ordinary calls are not assertions")
    func notAssertions() throws {
        let facts = try BodyFixture.facts("""
        let ledger = Ledger()
        ledger.post(amount: 3)
        Assert.that(x)
        recheck()
        """)
        #expect(facts.assertions.isEmpty)
    }

    // MARK: Context

    @Test("Assertions in closures count, in source order")
    func closures() throws {
        let facts = try BodyFixture.facts("""
        #expect(a == 1)
        withKnownIssue {
            #expect(b == 2)
        }
        propertyCheck { value in
            #expect(value >= 0)
        }
        """)
        #expect(facts.assertions.map(\.expected) == [["1"], ["2"], ["0"]])
    }

    @Test("Conditional: if body, else, guard body, switch case and ternary")
    func conditional() throws {
        let facts = try BodyFixture.facts("""
        #expect(a == 0)
        if ready { #expect(a == 1) } else { #expect(a == 2) }
        if #expect(a == 3) { }
        guard ok else { #expect(a == 4); return }
        switch mode { case .x: #expect(a == 5) default: break }
        _ = flag ? #expect(a == 6) : #expect(a == 7)
        #expect(a == 8)
        """)
        #expect(facts.assertions.map(\.isConditional) == [false, true, true, false, true, true, true, true, false])
    }

    @Test("Swallowed: inside a do body whose catch records nothing")
    func swallowed() throws {
        let facts = try BodyFixture.facts("""
        do { #expect(try f() == 1) } catch { }
        do { #expect(try f() == 2) } catch { Issue.record(error) }
        do { #expect(try f() == 3) } catch { XCTFail() }
        do { #expect(try f() == 4) } catch { throw error }
        do { #expect(try f() == 5) } catch { #expect(Bool(false)) }
        do { #expect(try f() == 6) } catch is ParseError { print("ignored") } catch { throw error }
        do { #expect(g() == 7) }
        """)
        #expect(facts.assertions.filter { !$0.expected.isEmpty }.map(\.isSwallowed) == [
            true, false, false, false, false, false, false,
        ])
    }
}
