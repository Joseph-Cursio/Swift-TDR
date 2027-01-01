import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Body comparator: control flow and unknown (SW-16a, D12)")
struct SwiftBodyComparatorControlFlowTests {
    // MARK: Control flow (SW-16a)

    @Test("A new try? is looser; removing one is stricter")
    func tryOptional() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("let v = try parse()\n#expect(v == 1)", "let v = try? parse()\n#expect(v == 1)"),
            .looser,
            reasons: ["new try?"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("let v = try? parse()\n#expect(v == 1)", "let v = try parse()\n#expect(v == 1)"),
            .stricter,
            reasons: ["try? removed"]
        )
    }

    @Test("try #require(try? f()) is the safe form: not a new try?")
    func safeTryOptional() throws {
        let comparison = try BodyFixture.compare("let v = try #require(f())", "let v = try #require(try? f())")
        #expect(comparison.kind == .structural)
    }

    @Test("A new early guard-return before the assertion is looser")
    func earlyReturn() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "let ledger = load()\n#expect(ledger?.total == 3)",
                "guard let ledger = load() else { return }\n#expect(ledger.total == 3)"
            ),
            .looser,
            reasons: ["new early return"]
        )
    }

    @Test("An assertion moved under an if is looser; moved out, stricter")
    func movedUnderIf() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(total == 3)", "if ready {\n#expect(total == 3)\n}"),
            .looser,
            reasons: ["assertion now conditional"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("if ready {\n#expect(total == 3)\n}", "#expect(total == 3)"),
            .stricter,
            reasons: ["assertion no longer conditional"]
        )
    }

    @Test("A catch that records an issue is not swallowing")
    func recordingCatch() throws {
        let comparison = try BodyFixture.compare(
            "let value = try parse(\"1\")\n#expect(value == 1)",
            "do {\nlet value = try parse(\"1\")\n#expect(value == 1)\n} catch {\nIssue.record(error)\n}"
        )
        // The new `Issue.record` is an added assertion: stricter, never looser.
        BodyFixture.expectAssertive(comparison, .stricter, reasons: ["assertion added: Issue.record"])
    }

    // MARK: Unknown

    @Test("A changed opaque helper is unknown")
    func opaqueChange() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("assertSnapshot(of: view, as: .image)", "assertSnapshot(of: view, as: .dump)"),
            .unknown,
            reasons: ["opaque assertion changed: assertSnapshot"]
        )
        let unchanged = try BodyFixture.compare(
            "let v = make()\nassertSnapshot(of: v)",
            "let w = make()\nassertSnapshot(of: v)"
        )
        #expect(unchanged.kind == .structural)
    }

    @Test("Unknown wins over every other direction")
    func unknownWins() throws {
        let comparison = try BodyFixture.compare(
            "verifyLedger(a)\n#expect(x == 1)",
            "verifyLedger(b)\n#expect(x <= 1)"
        )
        BodyFixture.expectAssertive(comparison, .unknown)
    }

    @Test("Syntax errors on either side are unknown")
    func syntaxErrors() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(x == 1)", "#expect(x == )"),
            .unknown,
            reasons: ["syntax errors"]
        )
        BodyFixture.expectAssertive(try BodyFixture.compare("let x = (1, ", "#expect(x == 1)"), .unknown)
    }
}
