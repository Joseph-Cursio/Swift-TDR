import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Revised D12: code that may never run counts as a condition: a `for` or `while` body, a
/// closure body unless the closure is an argument of the assertion or of a helper that always
/// runs it, and a nested function body; not a `repeat` body or a `defer`. Defect 6 of the third
/// pairing verifier.
@Suite("Assertions in code that may never run are conditional (D12)")
struct MayNeverRunConditionTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    private static func expectLooser(_ head: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(sut.ok)", head, sourceLocation: sourceLocation),
            .looser,
            reasons: ["assertion now conditional"],
            sourceLocation: sourceLocation
        )
    }

    @Test("Moving an assertion into a loop, a closure or a nested function is looser")
    func movingIn() throws {
        try Self.expectLooser("let check = { #expect(sut.ok) }")
        try Self.expectLooser("func check() { #expect(sut.ok) }")
        try Self.expectLooser("for _ in items { #expect(sut.ok) }")
        try Self.expectLooser("items.forEach { _ in #expect(sut.ok) }")
        try Self.expectLooser("while flag { #expect(sut.ok); break }")
        try Self.expectLooser("maybe?.run { #expect(sut.ok) }")
        try Self.expectLooser("Task { #expect(sut.ok) }")
    }

    @Test("Moving an assertion out of a loop is stricter")
    func movingOut() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("for _ in items { #expect(sut.ok) }", "#expect(sut.ok)"),
            .stricter,
            reasons: ["assertion no longer conditional"]
        )
    }

    @Test("repeat, defer, assertion arguments and always-running helpers are not conditions")
    func alwaysRuns() throws {
        let unconditional = [
            "repeat { #expect(sut.ok) } while flag",
            "defer { #expect(sut.ok) }",
            "withKnownIssue { #expect(sut.ok) }",
            "await confirmation { confirm in #expect(sut.ok) }",
            "measure { #expect(sut.ok) }",
            "XCTContext.runActivity(named: name) { _ in #expect(sut.ok) }",
            "autoreleasepool { #expect(sut.ok) }",
            "propertyCheck(input: gen) { value in #expect(sut.ok) }",
        ]
        for head in unconditional {
            let facts = try BodyFixture.facts(head)
            #expect(facts.assertions.map(\.isConditional) == [false], "\(head)")
        }
        let assertionArgument = try BodyFixture.xctest(
            "XCTAssertThrowsError(try f()) { error in XCTAssertTrue(error is ParseError) }"
        )
        #expect(assertionArgument.body.assertions.map(\.isConditional) == [false, false])
    }
}
