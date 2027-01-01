import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Round-2 inventory findings on D12's canonical forms: `arguments:` and opaque assertion text
/// are canonicalised like expected literals, integer and float literals compare by value, and
/// a `for … where` clause is a condition around the assertions in the loop.
@Suite("Canonical arguments, opaque text, numbers and loop filters (D8, D12)")
struct CanonicalFormattingTests {
    private static let path = "Tests/AppTests/T.swift"
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

    @Test(
        "A formatting-only edit to arguments: is no change (D8, D12)",
        arguments: [
            ("[1, 2]", "[1, 2,]"),
            ("[1_000, 2_000]", "[1000, 2000]"),
            ("[\n\"\"\"\na\n\"\"\"\n]", "[\n\"\"\"\na\n\"\"\",\n]"),
            ("[(1, \"a\"), (2, \"b\")]", "[\n(1, \"a\"), // first\n(2, \"b\"),\n]"),
        ]
    )
    func argumentsFormatting(base: String, head: String) throws {
        let source = { (arguments: String) in
            "@Test(arguments: \(arguments)) func f(value: Any) { #expect(check(value)) }"
        }
        let result = RevisionPairFixture.classifyFile(Self.path, base: source(base), head: source(head))
        let row = try RevisionPairFixture.row("AppTests/f(value:)", in: result)
        #expect(row.changeClass == .unchanged)
        #expect(row.reasons.isEmpty)
    }

    @Test("A changed argument value is still Modified-input")
    func argumentsValueChange() throws {
        let source = { (arguments: String) in "@Test(arguments: \(arguments)) func f(n: Int) { #expect(n > 0) }" }
        let result = RevisionPairFixture.classifyFile(Self.path, base: source("[1, 2]"), head: source("[1, 3,]"))
        let row = try RevisionPairFixture.row("AppTests/f(n:)", in: result)
        #expect(row.changeClass == .modifiedInput)
        #expect(row.reasons == ["arguments changed", "case 2 → 3"])
    }

    @Test(
        "A trailing comma or a number's spelling inside an opaque assertion is no change",
        arguments: [
            ("assertSnapshot(of: view, as: .image)", "assertSnapshot(of: view, as: .image,)"),
            ("verifyRows([1, 2])", "verifyRows([1, 2,])"),
            ("checkLimit(sut, 1_000)", "checkLimit(sut, 1000)"),
        ]
    )
    func opaqueFormatting(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.structural)
    }

    @Test("Any other edit to an opaque assertion is still unknown")
    func opaqueEdit() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("verifyRows([1, 2])", "verifyRows([1, 3])"),
            .unknown,
            reasons: ["opaque assertion changed: verifyRows"]
        )
    }

    @Test(
        "Integer and float literals of equal value are equal (5 = 5.0)",
        arguments: [
            ("#expect(ratio == 5)", "#expect(ratio == 5.0)"),
            ("#expect(ratio == 100)", "#expect(ratio == 1e2)"),
            ("XCTAssertEqual(ratio, 2, accuracy: 0.5)", "XCTAssertEqual(ratio, 2.0, accuracy: 0.5)"),
        ]
    )
    func integerEqualsFloat(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.structural)
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(ratio == 5)", "#expect(ratio == 5.5)"),
            .changed,
            reasons: ["expected 5 → 5.5"]
        )
    }

    @Test("Adding a for … where filter around an assertion is assertive/looser, like an if")
    func forWhereFilter() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "#expect(sut.isValid)",
                "for check in checks where check.isEnabled { #expect(sut.isValid) }"
            ),
            .looser,
            reasons: ["assertion now conditional"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "for check in checks where check.isEnabled { #expect(sut.isValid) }",
                "#expect(sut.isValid)"
            ),
            .stricter,
            reasons: ["assertion no longer conditional"]
        )
        // Revised D12: conditions are counted. A loop body is one condition and its `where` clause
        // another, so a `where` added to a loop makes the assertion deeper.
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "for issue in lint() { #expect(issue.isValid) }",
                "for issue in lint() where !issue.isSuppressed { #expect(issue.isValid) }"
            ),
            .looser,
            reasons: ["assertion under more conditions (1 → 2)"]
        )
    }
}
