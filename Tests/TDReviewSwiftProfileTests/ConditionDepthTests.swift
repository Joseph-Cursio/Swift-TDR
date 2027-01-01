import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Revised D12: conditions are counted, not flagged. An assertion's condition depth is the number
/// of enclosing conditions between it and the test body, so a condition added inside a loop or a
/// closure that was already a condition still reads looser (regression from the fifth pairing
/// round, where `isConditional` was a boolean).
@Suite("Condition depth: a deeper assertion is looser (D12)")
struct ConditionDepthTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    @Test("Each enclosing condition counts once, a `for … where` twice, `repeat` and `defer` not at all")
    func depthIsRecorded() throws {
        let facts = try BodyFixture.facts("""
        #expect(a)
        for x in items { #expect(x.ok) }
        for x in items { if x.isSimple { #expect(x.ok) } }
        for x in items where x.isSimple { #expect(x.ok) }
        items.forEach { x in if x.isSimple { #expect(x.ok) } }
        for x in items { switch x.kind { case .simple: #expect(x.ok) default: break } }
        if a { if b { #expect(c) } }
        repeat { #expect(d) } while e
        defer { #expect(f) }
        """)
        #expect(facts.assertions.map(\.conditionDepth) == [0, 1, 2, 2, 2, 2, 2, 0, 0])
        #expect(facts.assertions.map(\.isConditional) == [false, true, true, true, true, true, true, false, false])
    }

    @Test("Defect 1: an `if`, `where` or `switch` added inside a loop or closure reads looser")
    func conditionAddedInsideLoopOrClosure() throws {
        let heads = [
            "for x in items { if x.isSimple { #expect(x.ok) } }",
            "for x in items where x.isSimple { #expect(x.ok) }",
            "for x in items { switch x.kind { case .simple: #expect(x.ok) default: break } }",
        ]
        for head in heads {
            BodyFixture.expectAssertive(
                try BodyFixture.compare("for x in items { #expect(x.ok) }", head),
                .looser,
                reasons: ["assertion under more conditions (1 → 2)"]
            )
        }
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "items.forEach { x in #expect(x.ok) }",
                "items.forEach { x in if x.isSimple { #expect(x.ok) } }"
            ),
            .looser
        )
        BodyFixture.expectAssertive(
            SwiftBodyComparator().compare(
                base: try BodyFixture.xctest("for x in items { XCTAssertTrue(x.ok) }"),
                head: try BodyFixture.xctest("for x in items { if x.isSimple { XCTAssertTrue(x.ok) } }")
            ),
            .looser
        )
        // The existing gap: an `if` added inside an `if`.
        BodyFixture.expectAssertive(
            try BodyFixture.compare("if a { #expect(c) }", "if a { if b { #expect(c) } }"),
            .looser
        )
    }

    @Test("Removing an inner condition is stricter; the same depth under another spelling is no change")
    func shallowerAndSameDepth() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "for x in items { if x.isSimple { #expect(x.ok) } }",
                "for x in items { #expect(x.ok) }"
            ),
            .stricter,
            reasons: ["assertion under fewer conditions (2 → 1)"]
        )
        #expect(try BodyFixture.compare(
            "items.forEach { x in if x.isSimple { #expect(x.ok) } }",
            "for x in items { if x.isSimple { #expect(x.ok) } }"
        ) == Self.structural)
        #expect(try BodyFixture.compare(
            "for x in items { if flag { #expect(x.ok) } }",
            "if flag { for x in items { #expect(x.ok) } }"
        ) == Self.structural)
    }
}
