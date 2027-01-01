import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Body facts: control flow, inputs and budgets (SW-16a, D12, D13, D16)")
struct BodyFactsExtractionTests {
    @Test("try? outside assertions counts; try? inside an assertion's arguments does not")
    func tryOptional() throws {
        let facts = try BodyFixture.facts("""
        let value = try? parse("1")
        let required = try #require(try? parse("2"))
        #expect((try? parse("3")) == 3)
        XCTAssertNil(try? parse("4"))
        try? save()
        let forced = try! parse("5")
        """)
        #expect(facts.tryOptionalCount == 2)
    }

    @Test("Early returns before the last assertion count; returns in closures and nested functions do not")
    func earlyExits() throws {
        let facts = try BodyFixture.facts("""
        guard let ledger = makeLedger() else { return }
        let mapped = items.map { item in return item.amount }
        func helper() -> Int { return 1 }
        if skip { return }
        #expect(ledger.total == 3)
        return
        """)
        #expect(facts.earlyExitCount == 2)
    }

    @Test("A body without assertions has no early exits")
    func earlyExitsWithoutAssertions() throws {
        #expect(try BodyFixture.facts("guard ok else { return }\nrun()").earlyExitCount == 0)
    }

    @Test("Input literals: body literals in source order, without expected values or messages")
    func inputLiterals() throws {
        let facts = try BodyFixture.facts("""
        let ledger = Ledger(currency: "EUR", limit: -5, rate: 0.5, strict: true, parent: nil)
        ledger.post(3)
        #expect(ledger.balance(at: 7) == 3, "balance after posting \\(1)")
        XCTAssertEqual(ledger.count, 1, "message")
        """)
        #expect(facts.inputLiterals == ["\" EUR \"", "- 5", "0.5", "true", "nil", "3", "7"])
    }

    @Test("Literals in #if conditions are not inputs; string interpolations stay inside their literal")
    func literalEdges() throws {
        let facts = try BodyFixture.facts("""
        #if swift(>=6.0)
        let name = "a\\(1)b"
        #endif
        """)
        #expect(facts.inputLiterals == [#"" a \ ( 1 ) b ""#])
    }

    @Test("propertyCheck count: literals are trial budgets; absent or non-literal is nil")
    func trialBudgets() throws {
        let facts = try BodyFixture.facts("""
        try await propertyCheck(count: 1_000, input: Gen.int) { value in #expect(value == value) }
        try await propertyCheck(input: Gen.int) { _ in }
        try await propertyCheck(count: budget, input: Gen.int) { _ in }
        try await propertyCheck(count: 0x10) { _ in }
        """)
        #expect(facts.trialBudgets == [1_000, nil, nil, 16])
        // D13: the count literal is an input literal, canonicalised to its value (D12).
        #expect(facts.inputLiterals.contains("1000"))
    }

    @Test("Syntax errors in the body are recorded; a clean body has none")
    func syntaxErrors() throws {
        #expect(try BodyFixture.facts("#expect(x == )").hasSyntaxErrors)
        #expect(try BodyFixture.facts("let x = (1, ").hasSyntaxErrors)
        #expect(try !BodyFixture.facts("#expect(x == 1)").hasSyntaxErrors)
    }
}
