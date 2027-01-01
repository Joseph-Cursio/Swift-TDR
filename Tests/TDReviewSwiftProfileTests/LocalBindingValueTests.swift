import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Revised D12 binding pairing: what a local stands for at an assertion use. One regression test
/// per defect the fifth pairing verifier found: an uninitialised `let` assigned a comparison, a
/// mutation moved across an assertion, a closure call's arguments, a negated comparison local,
/// and a `var` assigned a literal (condition depth is in ``ConditionDepthTests``).
@Suite("Local binding values at a use: comparisons, mutation order, call arguments (D12)")
struct LocalBindingValueTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])
    private static let input = BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"])

    private static func expectChanged(
        _ comparison: BodyComparison,
        reasons: [String]? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) {
        BodyFixture.expectAssertive(comparison, .changed, reasons: reasons, sourceLocation: sourceLocation)
    }

    private static func xctest(_ base: String, _ head: String) throws -> BodyComparison {
        SwiftBodyComparator().compare(base: try BodyFixture.xctest(base), head: try BodyFixture.xctest(head))
    }

    @Test("Defect 2: an uninitialised `let` assigned a comparison reads as that comparison")
    func uninitialisedComparisonLocal() throws {
        let base = "let ok: Bool\nok = score >= 90\n"
        let head = "let ok: Bool\nok = score >= 50\n"
        Self.expectChanged(
            try BodyFixture.compare(base + "#expect(ok)", head + "#expect(ok)"),
            reasons: ["expected 90 → 50"]
        )
        Self.expectChanged(try Self.xctest(base + "XCTAssertTrue(ok)", head + "XCTAssertTrue(ok)"))
        let uninitialised = "let same: Bool\nsame = a == b\n#expect(same)"
        #expect(try BodyFixture.compare(uninitialised, "#expect(a == b)") == Self.structural)
        #expect(try BodyFixture.compare(base + "#expect(ok)", "#expect(score >= 90)") == Self.structural)
    }

    @Test("Defect 3: moving a mutation from after an assertion to before it changes what it asserts on")
    func mutationMovedAcrossAssertion() throws {
        let moved = "var x = f()\nx = g()\n#expect(x.ok)"
        Self.expectChanged(try BodyFixture.compare("var x = f()\n#expect(x.ok)\nx = g()", moved))
        Self.expectChanged(try BodyFixture.compare(
            "var x = f()\n#expect(x.ok)\nx = g()",
            "var y = f()\ny = g()\n#expect(y.ok)"
        ))
        Self.expectChanged(try BodyFixture.compare(
            "var x = f()\n#expect(x.a)\nx = g()\n#expect(x.b)",
            "var x = f()\nx = g()\n#expect(x.a)\n#expect(x.b)"
        ))
        // A mutation after every use of its binding is dropped.
        let trailing = "var x = f()\n#expect(x.ok)\nx = g()"
        #expect(try BodyFixture.compare("var x = f()\n#expect(x.ok)", trailing) == Self.structural)
        let facts = try BodyFixture.facts("var x = f()\n#expect(x.ok)\nx = g()")
        #expect(facts.bindings.map(\.mutations) == [[]])
        // An assertion added before or after an interleaved mutation is only stricter.
        let interleaved = "var x = f()\nx.start()\n#expect(x.a)\nx.stop()\n#expect(x.b)"
        BodyFixture.expectAssertive(try BodyFixture.compare(interleaved, interleaved + "\n#expect(x.c)"), .stricter)
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "var x = f()\nx.start()\n#expect(x.a)",
                "var x = f()\n#expect(x.c)\nx.start()\n#expect(x.a)"
            ),
            .stricter
        )
        #expect(try BodyFixture.compare(
            interleaved,
            "var sut = f()\nsut.start()\n#expect(sut.a)\nsut.stop()\n#expect(sut.b)"
        ) == Self.structural)
    }

    @Test("Defect 4: a closure parameter carries its call's arguments, so a different data source is changed")
    func closureCallArguments() throws {
        Self.expectChanged(try BodyFixture.compare(
            "sut.process(items) { result in #expect(result.ok) }",
            "sut.process(others) { result in #expect(result.ok) }"
        ))
        Self.expectChanged(try BodyFixture.compare(
            "sut.each(of: items) { item in #expect(item.ok) }",
            "sut.each(of: others) { item in #expect(item.ok) }"
        ))
        Self.expectChanged(try BodyFixture.compare(
            "run(items) { item in #expect(item.ok) }",
            "run(others) { x in #expect(x.ok) }"
        ))
        Self.expectChanged(try Self.xctest(
            "sut.fetch(validURL) { result in XCTAssertNotNil(try? result.get()) }",
            "sut.fetch(invalidURL) { result in XCTAssertNotNil(try? result.get()) }"
        ))
        #expect(try BodyFixture.compare(
            "sut.process(items) { result in #expect(result.ok) }",
            "sut.process(items, completion: { r in #expect(r.ok) })"
        ) == Self.structural)
        #expect(try BodyFixture.compare(
            "sut.process(count: 3) { r in #expect(r.ok) }",
            "sut.process(count: 4) { r in #expect(r.ok) }"
        ) == Self.input)
    }

    @Test("Defect 5: a `false` assertion on a comparison local reads as the negated comparison")
    func negatedComparisonLocal() throws {
        Self.expectChanged(
            try BodyFixture.compare("let ok = count == 3\n#expect(!ok)", "let ok = count == 1\n#expect(!ok)"),
            reasons: ["condition changed"]
        )
        Self.expectChanged(try Self.xctest(
            "let ok = count == 3\nXCTAssertFalse(ok)",
            "let ok = count == 1\nXCTAssertFalse(ok)"
        ))
        let negated = "let ok = count == 3\n#expect(!ok)"
        #expect(try BodyFixture.compare(negated, "#expect(!(count == 3))") == Self.structural)
        #expect(try BodyFixture.compare(negated, "let bad = count == 3\n#expect(!bad)") == Self.structural)
    }

    @Test("Defect 6: a `var` whose value at an assertion use is a literal assignment counts as that literal")
    func varLiteralAssignmentPromotion() throws {
        Self.expectChanged(
            try BodyFixture.compare(
                "var expected = 5\nexpected = 1\n#expect(c == expected)",
                "var expected = 5\nexpected = 2\n#expect(c == expected)"
            ),
            reasons: ["expected 1 → 2"]
        )
        Self.expectChanged(
            try BodyFixture.compare(
                "var limit: Int\nlimit = 5\nlimit = 10\n#expect(c <= limit)",
                "var limit: Int\nlimit = 5\nlimit = 1000\n#expect(c <= limit)"
            ),
            reasons: ["expected 10 → 1000"]
        )
        // Decided per use: the first use still sees the initializer.
        Self.expectChanged(
            try BodyFixture.compare(
                "var x = 5\n#expect(c == x)\nx = 6\n#expect(d == x)",
                "var x = 5\n#expect(c == x)\nx = 7\n#expect(d == x)"
            ),
            reasons: ["expected 6 → 7"]
        )
        // A conditional assignment is not the value at the use.
        #expect(try BodyFixture.compare(
            "var x = 5\nif flag { x = 6 }\n#expect(c == x)",
            "var x = 5\nif flag { x = 7 }\n#expect(c == x)"
        ) == Self.input)
        #expect(try BodyFixture.compare(
            "var expected = 5\nexpected = 1\n#expect(c == expected)",
            "var want = 5\nwant = 1\n#expect(c == want)"
        ) == Self.structural)
    }
}
