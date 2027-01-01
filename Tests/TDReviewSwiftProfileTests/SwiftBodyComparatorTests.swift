import TDReviewCore
import TDReviewSwiftProfile
import Testing

@Suite("Body comparator (CL-3, SW-16, SW-16a, D12, D13)")
struct SwiftBodyComparatorTests {
    // MARK: CL-3 acceptance

    @Test("CL-3: == 3 → <= 3 is assertive/looser")
    func equalToAtMost() throws {
        let comparison = try BodyFixture.compare("#expect(count == 3)", "#expect(count <= 3)")
        BodyFixture.expectAssertive(comparison, .looser, reasons: ["== → <="])
    }

    @Test("CL-3: renaming a local is structural")
    func renameLocal() throws {
        let comparison = try BodyFixture.compare(
            "let total = ledger.sum()\n#expect(total == 3)",
            "let sum = ledger.sum()\n#expect(sum == 3)"
        )
        #expect(comparison == BodyComparison(kind: .structural, direction: nil, reasons: []))
    }

    @Test("D12, E127: moving an assertion into a known issue is assertive/looser, and out of it stricter")
    func knownIssue() throws {
        let outside = "withKnownIssue { #expect(old() == 1) }\n#expect(total() == 3)"
        let inside = [
            "withKnownIssue { #expect(old() == 1)\n#expect(total() == 3) }",
            "withKnownIssue(\"bug\", { #expect(old() == 1)\n#expect(total() == 3) })",
            "withKnownIssue { #expect(old() == 1)\n#expect(total() == 3) } matching: { _ in true }",
        ]
        for body in inside {
            BodyFixture.expectAssertive(
                try BodyFixture.compare(outside, body), .looser, reasons: ["assertion now in withKnownIssue"]
            )
            BodyFixture.expectAssertive(
                try BodyFixture.compare(body, outside), .stricter, reasons: ["assertion no longer in withKnownIssue"]
            )
        }
        let matcher = try BodyFixture.facts(
            "withKnownIssue { run() } matching: { issue in #expect(ok(issue)); return true }"
        )
        #expect(matcher.assertions.map(\.isInKnownIssue) == [false])
    }

    @Test("CL-3: wrapping an assertion in a swallowing do/catch is assertive/looser")
    func swallowingCatch() throws {
        let comparison = try BodyFixture.compare(
            "let value = try parse(\"1\")\n#expect(value == 1)",
            "do {\nlet value = try parse(\"1\")\n#expect(value == 1)\n} catch {\n}"
        )
        BodyFixture.expectAssertive(comparison, .looser, reasons: ["assertion now in swallowing catch"])
    }

    @Test("CL-3: changing a literal argument is input")
    func literalArgument() throws {
        let comparison = try BodyFixture.compare("#expect(square(2) == 4)", "#expect(square(3) == 4)")
        #expect(comparison == BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"]))
    }

    // MARK: Strength and tolerance

    @Test("#require → #expect is looser; the reverse is stricter")
    func strength() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("try #require(x == 1)", "#expect(x == 1)"),
            .looser,
            reasons: ["#require → #expect"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(x == 1)", "try #require(x == 1)"),
            .stricter,
            reasons: ["#expect → #require"]
        )
    }

    @Test("A larger accuracy is looser, a smaller one stricter, a non-numeric change changed")
    func tolerance() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("XCTAssertEqual(r, 0.5, accuracy: 0.01)", "XCTAssertEqual(r, 0.5, accuracy: 0.1)"),
            .looser,
            reasons: ["accuracy 0.01 → 0.1"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("XCTAssertEqual(r, 0.5, accuracy: 0.1)", "XCTAssertEqual(r, 0.5, accuracy: 0.01)"),
            .stricter
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("XCTAssertEqual(r, 0.5)", "XCTAssertEqual(r, 0.5, accuracy: 0.1)"),
            .looser,
            reasons: ["accuracy none → 0.1"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("XCTAssertEqual(r, 0.5, accuracy: eps)", "XCTAssertEqual(r, 0.5, accuracy: tol)"),
            .changed
        )
    }

    @Test("XCTest to Swift Testing with the same signature is structural")
    func frameworkMigration() throws {
        let comparison = try BodyFixture.compare("XCTAssertEqual(total, 3)", "#expect(total == 3)")
        #expect(comparison.kind == .structural)
    }

    // MARK: Relations and expected values

    @Test(
        "Relation changes: widening is looser, narrowing stricter, anything else changed",
        arguments: [
            ("==", ">=", AssertionDirection.looser),
            ("<", "<=", .looser),
            (">", ">=", .looser),
            ("<=", "==", .stricter),
            (">=", ">", .stricter),
            ("==", "!=", .changed),
            ("<", ">", .changed),
        ]
    )
    func relations(base: String, head: String, direction: AssertionDirection) throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(x \(base) 3)", "#expect(x \(head) 3)"),
            direction,
            reasons: ["\(base) → \(head)"]
        )
    }

    @Test("A changed expected literal is changed")
    func expectedLiteral() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(total == 3)", "#expect(total == 4)"),
            .changed,
            reasons: ["expected 3 → 4"]
        )
    }

    @Test("An added assertion is stricter; a removed one looser")
    func addedAndRemoved() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(a == 1)", "#expect(a == 1)\n#expect(b == 2)"),
            .stricter,
            reasons: ["assertion added: #expect =="]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("#expect(a == 1)\n#expect(b)", "#expect(a == 1)"),
            .looser,
            reasons: ["assertion removed: #expect"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("XCTAssertNil(a)\nXCTAssertNotNil(b)", "XCTAssertNotNil(b)"),
            .looser,
            reasons: ["assertion removed: XCTAssertNil"]
        )
    }

    @Test("Looser together with stricter is changed")
    func mixed() throws {
        let comparison = try BodyFixture.compare(
            "try #require(a == 1)\n#expect(b <= 2)",
            "#expect(a == 1)\n#expect(b == 2)"
        )
        BodyFixture.expectAssertive(comparison, .changed, reasons: ["#require → #expect", "<= → =="])
    }

    @Test("Reordering assertions is not a change")
    func reordered() throws {
        let comparison = try BodyFixture.compare("#expect(a == 1)\n#expect(b == 2)", "#expect(b == 2)\n#expect(a == 1)")
        #expect(comparison.kind == .structural)
    }

    // MARK: Structural and input

    @Test("A message-only change is structural")
    func messageOnly() throws {
        let comparison = try BodyFixture.compare(
            #"#expect(total == 3, "before")"#,
            #"#expect(total == 3, "after")"#
        )
        #expect(comparison.kind == .structural)
        let xct = try BodyFixture.compare(#"XCTAssertEqual(total, 3, "before")"#, #"XCTAssertEqual(total, 3, "after")"#)
        #expect(xct.kind == .structural)
    }

    @Test("A propertyCheck count change is input (D13)")
    func trialCount() throws {
        let comparison = try BodyFixture.compare(
            "try await propertyCheck(count: 100) { v in #expect(v >= 0) }",
            "try await propertyCheck(count: 10) { v in #expect(v >= 0) }"
        )
        #expect(comparison == BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"]))
    }

    @Test("An arguments: change is input (D8)")
    func argumentsChange() throws {
        let comparison = try BodyFixture.compareSources(
            "@Test(arguments: [1, 2]) func t(value: Int) { #expect(value > 0) }",
            "@Test(arguments: [1, 2, 3]) func t(value: Int) { #expect(value > 0) }"
        )
        #expect(comparison == BodyComparison(kind: .input, direction: nil, reasons: ["arguments changed"]))
    }

    @Test("Input reasons come in a fixed order")
    func inputReasonOrder() throws {
        let comparison = try BodyFixture.compareSources(
            "@Test(arguments: [1]) func t(value: Int) { #expect(f(value, 1) > 0) }",
            "@Test(arguments: [2]) func t(value: Int) { #expect(f(value, 2) > 0) }"
        )
        #expect(comparison.reasons == ["literal input changed", "arguments changed"])
    }

    @Test("Assertive takes precedence over input")
    func assertiveOverInput() throws {
        let comparison = try BodyFixture.compare("#expect(square(2) == 4)", "#expect(square(3) <= 4)")
        BodyFixture.expectAssertive(comparison, .looser)
    }

    @Test("Reason text never carries bill-of-health wording (FI-9)")
    func reasonWording() throws {
        let comparisons = [
            try BodyFixture.compare("try #require(x == 1)", "#expect(x <= 2)"),
            try BodyFixture.compare("#expect(x == 1)", "do { #expect(try f() == 1) } catch {}"),
            try BodyFixture.compare("assertA(x)", "assertA(y)"),
        ]
        for reason in comparisons.flatMap(\.reasons) {
            #expect(DenyList.violations(in: reason).isEmpty, "\(reason)")
        }
    }
}
