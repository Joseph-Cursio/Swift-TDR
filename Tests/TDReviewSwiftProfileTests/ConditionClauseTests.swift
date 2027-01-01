import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Revised D12 clause counting, from the seventh round's regression check: an `else` always
/// counts one, a top-level `&&` splits a clause also in `for … where`, `case … where`, `while` and
/// through parentheses, the k-th `switch` case counts k, and a `continue` / `break` statement
/// skips later statements with or without an `else`, also from inside a `do` block.
@Suite("Condition clause counting (revised D12)")
struct ConditionClauseTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    private static func expectStructural(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        #expect(
            try BodyFixture.compare(base, head, sourceLocation: sourceLocation) == structural,
            "\(base) → \(head)",
            sourceLocation: sourceLocation
        )
    }

    private static func depths(_ body: String, sourceLocation: SourceLocation = #_sourceLocation) throws -> [Int] {
        try BodyFixture.facts(body, sourceLocation: sourceLocation).assertions.map(\.conditionDepth)
    }

    @Test("Defect 1: narrowing `else` to `else if b`, or inserting an `else if` before it, is looser")
    func elseIfCountsTheElse() throws {
        #expect(try Self.depths("if a { #expect(x.a) } else if b { #expect(x.b) }") == [1, 2])
        let pairs: [(String, String)] = [
            (
                "if a { #expect(x.a) } else { #expect(x.b) }",
                "if a { #expect(x.a) } else if b { #expect(x.b) }"
            ),
            (
                "for x in xs { if x.a { #expect(x.p) } else { #expect(x.q) } }",
                "for x in xs { if x.a { #expect(x.p) } else if x.b { #expect(x.q) } }"
            ),
            (
                "if result.isSuccess { #expect(result.value != nil) } else { #expect(result.error != nil) }",
                "if result.isSuccess { #expect(result.value != nil) } "
                    + "else if result.isFailure { #expect(result.error != nil) }"
            ),
        ]
        for (base, head) in pairs {
            BodyFixture.expectAssertive(try BodyFixture.compare(base, head), .looser)
        }
    }

    @Test("Defect 2: `else { if b }` and `else if b` are the same spelling")
    func nestedIfInElseEqualsElseIf() throws {
        let nested = "if a { #expect(x.a) } else { if b { #expect(x.b) } }"
        let chained = "if a { #expect(x.a) } else if b { #expect(x.b) }"
        try Self.expectStructural(nested, chained)
        try Self.expectStructural(chained, nested)
    }

    @Test("Defect 5: a `for … where a && b` clause splits like `if a && b` and `guard a && b … continue`")
    func whereClauseConjunction() throws {
        let filtered = "for x in xs where x.a && x.b { #expect(x.ok) }"
        try Self.expectStructural(filtered, "for x in xs { if x.a && x.b { #expect(x.ok) } }")
        try Self.expectStructural(filtered, "for x in xs { guard x.a && x.b else { continue }; #expect(x.ok) }")
        try Self.expectStructural(filtered, "for x in xs where x.a { if x.b { #expect(x.ok) } }")
    }

    @Test("Defect 6: a parenthesised conjunction counts its operands")
    func parenthesisedConjunction() throws {
        try Self.expectStructural("if (a && b) { #expect(x.ok) }", "if a && b { #expect(x.ok) }")
        #expect(try Self.depths("if (a && b) && c { #expect(x.ok) }") == [3])
        #expect(try Self.depths("if a || b && c { #expect(x.ok) }") == [1])
    }

    @Test("Defect 7: `case … where c` counts the `where`; the k-th case counts k")
    func switchCaseWhere() throws {
        try Self.expectStructural(
            "switch k { case .a where c: #expect(x.ok) default: break }",
            "if k == .a && c { #expect(x.ok) }"
        )
        try Self.expectStructural(
            "switch k { case .a: #expect(x.a) case .b: #expect(x.b) default: #expect(x.c) }",
            "if k == .a { #expect(x.a) } else if k == .b { #expect(x.b) } else { #expect(x.c) }"
        )
    }

    @Test("Defect 8: `if c { continue } else { … }` and a skip inside a `do` block skip later statements")
    func skippingWithElseAndInsideDo() throws {
        try Self.expectStructural(
            "for x in xs { if x.skip { continue }; log(x); #expect(x.ok) }",
            "for x in xs { if x.skip { continue } else { log(x) }; #expect(x.ok) }"
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "for x in xs { #expect(x.ok) }",
                "for x in xs { if x.skip { continue } else { log(x) }; #expect(x.ok) }"
            ),
            .looser
        )
        try Self.expectStructural(
            "for r in rs { do { guard r.ready else { continue } }; #expect(r.ok) }",
            "for r in rs { guard r.ready else { continue }; #expect(r.ok) }"
        )
    }

    @Test("A `while` body counts its condition's clauses")
    func whileConjunction() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("while a { #expect(x.ok) }", "while a && b { #expect(x.ok) }"),
            .looser
        )
        try Self.expectStructural("while a && b { #expect(x.ok) }", "while a, b { #expect(x.ok) }")
    }
}
