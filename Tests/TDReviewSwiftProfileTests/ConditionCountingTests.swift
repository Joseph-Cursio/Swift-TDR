import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D12, from the sixth pairing round's verification: equivalent spellings of the same conditions
/// count the same, a skipping `guard … continue` counts like `for … where`, a mutation deferred in
/// the test body runs after the assertions, and a mutation later in a loop body is seen by the
/// next iteration.
@Suite("Condition counting and mutation position (D12)")
struct ConditionCountingTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    @Test("Merging or splitting conditions is structural: `if a, b`, `&&`, nested `if`, combined `if let`")
    func mergedAndSplitConditions() throws {
        let pairs: [(String, String)] = [
            ("if a { if b { #expect(x.ok) } }", "if a, b { #expect(x.ok) }"),
            ("if a { if b { #expect(x.ok) } }", "if a && b { #expect(x.ok) }"),
            (
                "if let u = opt { if let v = u.child { #expect(v.ok) } }",
                "if let u = opt, let v = u.child { #expect(v.ok) }"
            ),
        ]
        for (base, head) in pairs {
            #expect(try BodyFixture.compare(base, head) == Self.structural, "\(base) → \(head)")
        }
    }

    @Test("An `else if` chain and a `switch` over the same cases count the same")
    func elseIfChainMatchesSwitch() throws {
        let chain = "if k == .a { #expect(x.a) } else if k == .b { #expect(x.b) } else { #expect(x.c) }"
        let facts = try BodyFixture.facts(chain)
        #expect(facts.assertions.map(\.conditionDepth) == [1, 2, 2])
        let switchFacts = try BodyFixture.facts(
            "switch k { case .a: #expect(x.a) case .b: #expect(x.b) default: #expect(x.c) }"
        )
        #expect(switchFacts.assertions.map(\.conditionDepth) == [1, 2, 2])
    }

    @Test("A plain `else` still counts one, and an `if` added inside an `if` is still looser")
    func plainElseAndNestedIf() throws {
        let facts = try BodyFixture.facts("if a { #expect(x) } else { #expect(y) }")
        #expect(facts.assertions.map(\.conditionDepth) == [1, 1])
        BodyFixture.expectAssertive(
            try BodyFixture.compare("if a { #expect(c) }", "if a { if b { #expect(c) } }"),
            .looser
        )
    }

    @Test("`guard … else { continue }` added in a loop is looser; `where` → `guard … continue` is structural")
    func skippingGuard() throws {
        for head in [
            "for x in xs { guard x.isSimple else { continue }; #expect(x.ok) }",
            "for x in xs { if !x.isSimple { continue }; #expect(x.ok) }",
            "for x in xs { guard x.isSimple else { break }; #expect(x.ok) }",
        ] {
            BodyFixture.expectAssertive(try BodyFixture.compare("for x in xs { #expect(x.ok) }", head), .looser)
        }
        #expect(try BodyFixture.compare(
            "for x in xs where x.isSimple { #expect(x.ok) }",
            "for x in xs { guard x.isSimple else { continue }; #expect(x.ok) }"
        ) == Self.structural)
    }

    @Test("A `guard … else { return }` is an early exit, not an extra condition depth")
    func returningGuardIsNotDepth() throws {
        let facts = try BodyFixture.facts("guard ready else { return }\n#expect(x.ok)")
        #expect(facts.assertions.map(\.conditionDepth) == [0])
    }

    @Test("A deferred mutation runs after the assertions: adding or changing it is structural")
    func deferredMutation() throws {
        let base = "var server = Server()\n#expect(server.isRunning)"
        #expect(try BodyFixture.compare(
            base,
            "var server = Server()\ndefer { server.stop() }\n#expect(server.isRunning)"
        ) == Self.structural)
        #expect(try BodyFixture.compare(
            "var server = Server()\ndefer { server.stop() }\n#expect(server.isRunning)",
            "var server = Server()\ndefer { server.reset() }\n#expect(server.isRunning)"
        ) == Self.structural)
    }

    @Test("A mutation after the assertion in the same loop body is seen by the next iteration")
    func loopCarriedMutation() throws {
        let base = "var sut = Machine()\nfor input in inputs { #expect(sut.isValid); sut.feed(input) }"
        for head in [
            "var sut = Machine()\nfor input in inputs { #expect(sut.isValid); sut.feed(validInput) }",
            "var sut = Machine()\nfor input in inputs { #expect(sut.isValid) }",
        ] {
            let comparison = try BodyFixture.compare(base, head)
            #expect(comparison.kind == .assertive, "\(head)")
        }
        // Outside a loop, a mutation after the last use is still dropped.
        #expect(try BodyFixture.compare(
            "var x = start()\n#expect(x.ok)\nx.feed(a)",
            "var x = start()\n#expect(x.ok)\nx.feed(b)"
        ) == Self.structural)
    }
}
