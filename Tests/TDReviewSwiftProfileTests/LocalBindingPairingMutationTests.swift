import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Revised D12 binding pairing: recorded mutations, pattern and uninitialised definitions,
/// per-use literal promotion, comparison locals and tolerances. One regression test per defect
/// the third pairing verifier found (closure-parameter and may-never-run defects are in
/// ``LocalBindingClosureParameterTests`` and ``MayNeverRunConditionTests``).
@Suite("Local binding pairing: mutations, promotion and tolerances (D12)")
struct LocalBindingPairingMutationTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])
    private static let input = BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"])

    private static func expectChanged(
        _ base: String,
        _ head: String,
        reasons: [String]? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(base, head, sourceLocation: sourceLocation),
            .changed,
            reasons: reasons,
            sourceLocation: sourceLocation
        )
    }

    private static func expectStructural(
        _ base: String,
        _ head: String,
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws {
        #expect(try BodyFixture.compare(base, head, sourceLocation: sourceLocation) == structural,
                sourceLocation: sourceLocation)
    }

    private static func xctest(_ base: String, _ head: String) throws -> BodyComparison {
        SwiftBodyComparator().compare(base: try BodyFixture.xctest(base), head: try BodyFixture.xctest(head))
    }

    @Test("Defect 2: an added reassignment of a var is changed even when the name is kept")
    func addedReassignment() throws {
        try Self.expectChanged(
            "var sut = makeSUT()\nsut.start()\n#expect(sut.ok)",
            "var sut = makeSUT()\nsut = makeFake()\n#expect(sut.ok)"
        )
        try Self.expectChanged("var v = f()\n#expect(v.ok)", "var v = f()\nv = g()\n#expect(v.ok)")
        try Self.expectChanged("var x = make()\n#expect(x.ok)", "var x = make()\nmutate(&x)\n#expect(x.ok)")
        try Self.expectChanged(
            "if var x = opt { x.fix(); #expect(x.ok) }",
            "if var x = opt { x = fake(); #expect(x.ok) }"
        )
        // Assigning a member of a `let` (a reference) does not mutate the binding: it still
        // pairs by name whatever its initializer became (the known limit).
        try Self.expectStructural(
            "let model = Model()\nmodel.path = dir\n#expect(model.isEmpty)",
            "let model = Model(defaults: store)\nmodel.path = dir\n#expect(model.isEmpty)"
        )
        // The same mutations on both sides still pair by name.
        try Self.expectStructural(
            "var sut = makeSUT()\nsut.start()\n#expect(sut.ok)",
            "var sut = makeSUT()\nsut.start()\nlog(other)\n#expect(sut.ok)"
        )
    }

    @Test("A mutated local pairs by its definition, mutations included")
    func reassignedRename() throws {
        #expect(try BodyFixture.compare(
            "var total = start()\ntotal += 1\n#expect(total.isEven)",
            "var sum = start()\nsum += 1\n#expect(sum.isEven)"
        ) == Self.structural)
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "var total = start()\ntotal += 1\n#expect(total.isEven)",
                "var sum = start()\nsum += step\n#expect(sum.isEven)"
            ),
            .changed
        )
        // Literals in a mutation are masked for pairing, like those of an initializer: inputs.
        #expect(try BodyFixture.compare(
            "var total = start()\ntotal += 1\n#expect(total.isEven)",
            "var sum = start()\nsum += 2\n#expect(sum.isEven)"
        ) == Self.input)
    }

    @Test("Defect 3: another use of a literal local elsewhere does not change its promotion")
    func perUsePromotion() throws {
        let assertion = "\n#expect(xs.count == n)"
        try Self.expectStructural("let n = 5" + assertion, "let n = 5\nprint(n)" + assertion)
        try Self.expectStructural("let n = 5\nprint(n)" + assertion, "let n = 5" + assertion)
        try Self.expectStructural("let n = 5" + assertion, "let n = 5\nmake(n)" + assertion)
        try Self.expectChanged("let n = 5\nprint(n)" + assertion, "let n = 6" + assertion, reasons: ["expected 5 → 6"])
    }

    @Test("Defect 4: a tolerance goes through placeholders, pairing and promotion")
    func toleranceLocals() throws {
        BodyFixture.expectAssertive(
            try Self.xctest(
                "let tol = 0.01\nXCTAssertEqual(x, y, accuracy: tol)",
                "let tol = 0.5\nXCTAssertEqual(x, y, accuracy: tol)"
            ),
            .looser,
            reasons: ["accuracy 0.01 → 0.5"]
        )
        #expect(try Self.xctest(
            "XCTAssertEqual(x, y, accuracy: 0.01)",
            "let tol = 0.01\nXCTAssertEqual(x, y, accuracy: tol)"
        ) == Self.structural)
        #expect(try Self.xctest(
            "let tol = 0.01\nXCTAssertEqual(x, y, accuracy: tol)",
            "let eps = 0.01\nXCTAssertEqual(x, y, accuracy: eps)"
        ) == Self.structural)
        // A non-literal tolerance local pairs like any local: its literal is an input.
        #expect(try Self.xctest(
            "let tol = base * 2\nXCTAssertEqual(x, y, accuracy: tol)",
            "let tol = base * 200\nXCTAssertEqual(x, y, accuracy: tol)"
        ) == Self.input)
        BodyFixture.expectAssertive(
            try Self.xctest(
                "let tol = base * 2\nXCTAssertEqual(x, y, accuracy: tol)",
                "let eps = other * 2\nXCTAssertEqual(x, y, accuracy: eps)"
            ),
            .changed,
            reasons: ["accuracy base * 2 → other * 2"]
        )
    }

    @Test("Defect 5: a truth assertion on a comparison local reads as that comparison, paired or not")
    func pairedComparisonLocal() throws {
        try Self.expectChanged(
            "let passed = score >= 90\n#expect(passed)",
            "let passed = score >= 50\n#expect(passed)",
            reasons: ["expected 90 → 50"]
        )
        try Self.expectChanged(
            "let passed = score >= 90\n#expect(passed)",
            "let ok = score >= 50\n#expect(ok)",
            reasons: ["expected 90 → 50"]
        )
        BodyFixture.expectAssertive(
            try Self.xctest(
                "let passed = score >= 90\nXCTAssertTrue(passed)",
                "let passed = score >= 50\nXCTAssertTrue(passed)"
            ),
            .changed,
            reasons: ["expected 90 → 50"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare("let ok = a < b\n#expect(ok)", "let ok = a <= b\n#expect(ok)"),
            .looser,
            reasons: ["< → <="]
        )
        try Self.expectStructural("let passed = score >= 90\n#expect(passed)", "let ok = score >= 90\n#expect(ok)")
    }

    @Test("Defect 7: renaming a var, a catch or case binding or an uninitialised let is structural")
    func definitionlessRenames() throws {
        try Self.expectStructural(
            "var sut = makeSUT()\n#expect(sut.ok)",
            "var subject = makeSUT()\n#expect(subject.ok)"
        )
        try Self.expectStructural(
            "var request = makeRequest()\n" + #"request.method = "POST""# + "\n#expect(request.isValid)",
            "var req = makeRequest()\n" + #"req.method = "POST""# + "\n#expect(req.isValid)"
        )
        try Self.expectStructural(
            "do { try f() } catch let err { #expect(err.isFatal) }",
            "do { try f() } catch let e { #expect(e.isFatal) }"
        )
        try Self.expectStructural(
            "do { try f() } catch { #expect(error.isFatal) }",
            "do { try f() } catch let e { #expect(e.isFatal) }"
        )
        try Self.expectStructural(
            "if case let .ok(value) = r { #expect(value.isFresh) }",
            "if case let .ok(v) = r { #expect(v.isFresh) }"
        )
        try Self.expectStructural("let x: Item\nx = make()\n#expect(x.ok)", "let y: Item\ny = make()\n#expect(y.ok)")
        // The source still matters.
        try Self.expectChanged(
            "if case let .ok(value) = r { #expect(value.isFresh) }",
            "if case let .err(v) = r { #expect(v.isFresh) }"
        )
        try Self.expectChanged("let x: Item\nx = make()\n#expect(x.ok)", "let y: Item\ny = fake()\n#expect(y.ok)")
        try Self.expectChanged(
            "do { try f() } catch let err as ParseError { #expect(err.isFatal) }",
            "do { try f() } catch let e as IOError { #expect(e.isFatal) }"
        )
    }
}
