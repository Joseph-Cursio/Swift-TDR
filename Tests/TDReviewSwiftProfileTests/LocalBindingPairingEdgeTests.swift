import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D12 binding pairing, the last edge cases: one regression test per defect the second pairing
/// verifier found (closure depth when inlining, marked spellings, nested functions, for-in
/// pairing, `var` locals, paired literal locals, comparison locals and assertion messages).
@Suite("Local binding pairing edge cases (D12)")
struct LocalBindingPairingEdgeTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])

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

    @Test("Defect 1: an inlined form is shifted by the closures between the use and the text root")
    func inlinedClosureDepth() throws {
        // Every id is positive → some record is positive.
        try Self.expectChanged(
            "#expect(ids.allSatisfy { id in records.contains { _ in id > 0 } })",
            "let anyPositive = records.contains { $0 > 0 }\n#expect(ids.allSatisfy { id in anyPositive })"
        )
        try Self.expectChanged(
            "#expect(users.allSatisfy { u in admins.contains { a in u.isActive } })",
            "let anyActive = admins.contains { a in a.isActive }\n#expect(users.allSatisfy { u in anyActive })"
        )
        // Extracting an inner closure-bearing expression out of a subject closure is structural.
        try Self.expectStructural(
            "#expect(ys.allSatisfy { y in xs.filter { $0 > 0 }.contains(y) })",
            "let positives = xs.filter { $0 > 0 }\n#expect(ys.allSatisfy { y in positives.contains(y) })"
        )
        // Inlining recursively shifts each level by its own closures.
        try Self.expectStructural(
            "#expect(zs.allSatisfy { z in ys.allSatisfy { y in xs.filter { $0 > 0 }.contains(y) } })",
            "let positives = xs.filter { $0 > 0 }\nlet inner = ys.allSatisfy { y in positives.contains(y) }\n"
                + "#expect(zs.allSatisfy { z in inner })"
        )
    }

    @Test("Defect 2: a marked spelling carries its kind group and reassignment")
    func markedSpellingKinds() throws {
        let catchBinding = "do { try f() } catch let err { #expect(err.isFatal) }"
        let fabricated = "var err = makeErr()\nerr = other()\ndo { try f() } catch { #expect(err.isFatal) }"
        try Self.expectChanged(catchBinding, fabricated)
        try Self.expectChanged(fabricated, catchBinding)
        try Self.expectChanged(
            "do { try f() } catch { #expect(error is ParseError) }",
            "var error: Error = FakeError()\nerror = FakeError()\n"
                + "do { try f() } catch let e { #expect(error is ParseError) }"
        )
        try Self.expectChanged(
            "switch result { case .ok(let value): #expect(value.isFresh) default: break }",
            "let value: Item\nvalue = makeFake()\n"
                + "switch result { case .ok: #expect(value.isFresh) default: break }"
        )
        // Two pattern bindings of one name still pair.
        try Self.expectStructural(catchBinding, "do { try g() } catch let err { #expect(err.isFatal) }")
    }

    @Test("Defect 3: a nested function is a local; a callee resolves to it")
    func nestedFunction() throws {
        try Self.expectChanged(
            "#expect(isValid(x))",
            "func isValid(_ value: Int) -> Bool { stub }\n#expect(isValid(x))"
        )
        let xctest = { (body: String) in try BodyFixture.xctest(body) }
        BodyFixture.expectAssertive(
            SwiftBodyComparator().compare(
                base: try xctest("XCTAssertTrue(isValid(x))"),
                head: try xctest("func isValid(_ value: Int) -> Bool { value == value }\nXCTAssertTrue(isValid(x))")
            ),
            .changed
        )
        // The definition is the canonical signature and body: renaming the function and its
        // parameter is structural, a renamed function with another body is changed.
        try Self.expectStructural(
            "func check(_ v: Int) -> Bool { v > 0 }\n#expect(check(x))",
            "func isPositive(_ w: Int) -> Bool { w > 0 }\n#expect(isPositive(x))"
        )
        try Self.expectChanged(
            "func check(_ v: Int) -> Bool { v > 0 }\n#expect(check(x))",
            "func isPositive(_ w: Int) -> Bool { w >= 0 }\n#expect(isPositive(x))"
        )
        // A nested function passed as a value is a use too.
        try Self.expectChanged(
            "#expect(xs.allSatisfy(isValid))",
            "func isValid(_ value: Int) -> Bool { true }\n#expect(xs.allSatisfy(isValid))"
        )
        // A nested function does not pair by name with a closure local.
        try Self.expectChanged(
            "let check: (Int) -> Bool = { $0 > 0 }\n#expect(check(x))",
            "func check(_ v: Int) -> Bool { v > 0 }\n#expect(check(x))"
        )
    }

    @Test("Defect 4: a for-in loop variable pairs by name only with another for-in variable")
    func forInPairing() throws {
        try Self.expectChanged(
            "for item in items { #expect(item.isValid) }",
            "let item = items.last!\n#expect(item.isValid)"
        )
        try Self.expectChanged(
            "for item in items { #expect(item.id == item.expectedID) }",
            "let item = items.last!\n#expect(item.id == item.expectedID)"
        )
        try Self.expectStructural(
            "for x in xs { #expect(x.isValid) }",
            "for (_, x) in xs.enumerated() { #expect(x.isValid) }"
        )
    }

    @Test("Defect 5: a literal local whose every use is a whole comparison operand is expected, paired or not")
    func pairedLiteralLocal() throws {
        try Self.expectChanged(
            "let minimum = 5\n#expect(count >= minimum)",
            "let minimum = 1\n#expect(count >= minimum)",
            reasons: ["expected 5 → 1"]
        )
        try Self.expectChanged(
            "let expected = 5\n#expect(count == expected)",
            "let wanted = 6\n#expect(count == wanted)",
            reasons: ["expected 5 → 6"]
        )
        try Self.expectStructural("let minimum = 5\n#expect(count >= minimum)", "let low = 5\n#expect(count >= low)")
        try Self.expectStructural("let minimum = 5\n#expect(count >= minimum)", "#expect(count >= 5)")
    }

    @Test("Defect 6: a var local's mutations join its definition")
    func varIsReassigned() throws {
        try Self.expectChanged(
            "let cache = makeCache()\n#expect(cache.isWarm)",
            "var cache = makeCache()\ncache.reset()\n#expect(cache.isWarm)"
        )
        try Self.expectChanged(
            "let list = load()\n#expect(!list.isEmpty)",
            "var list = load()\nlist.removeAll()\n#expect(!list.isEmpty)"
        )
        try Self.expectChanged(
            "if let x = opt { #expect(x.ok) }",
            "if var x = opt { x.fix(); #expect(x.ok) }"
        )
        // Revised D12: a var with mutations pairs by name only with an equal definition, so a
        // swapped initializer is changed; a rename with the same definition is structural.
        try Self.expectChanged(
            "var list = load()\nlist.sort()\n#expect(!list.isEmpty)",
            "var list = fetch()\nlist.sort()\n#expect(!list.isEmpty)"
        )
        try Self.expectStructural(
            "var list = load()\nlist.sort()\n#expect(!list.isEmpty)",
            "var items = load()\nitems.sort()\n#expect(!items.isEmpty)"
        )
    }

    @Test("Defect 7a: a truth assertion on an unpaired comparison local reads as that comparison")
    func comparisonLocal() throws {
        try Self.expectStructural("let matches = a == b\n#expect(matches)", "#expect(a == b)")
        try Self.expectStructural("#expect(count == 3)", "let ok = count == 3\n#expect(ok)")
        try Self.expectStructural("let ok = 3 < count\nXCTAssertTrue(ok)", "#expect(count > 3)")
        try Self.expectChanged("let ok = count == 3\n#expect(ok)", "#expect(count == 4)", reasons: ["expected 3 → 4"])
        try Self.expectChanged("let ok = count == 3\n#expect(ok)", "#expect(count != 3)")
    }

    @Test("Defect 7b: uses inside assertion messages do not count")
    func messageUses() throws {
        try Self.expectStructural(
            "let limit = 5\n" + #"#expect(count < limit, "limit \(limit)")"#,
            #"#expect(count < 5, "limit 5")"#
        )
        try Self.expectChanged(
            "let limit = 5\n" + #"#expect(count < limit, "limit \(limit)")"#,
            "let limit = 3\n" + #"#expect(count < limit, "limit \(limit)")"#,
            reasons: ["expected 5 → 3"]
        )
        try Self.expectStructural(
            "let limit = 5\n" + #"XCTAssertLessThan(count, limit, "limit \(limit)")"#,
            #"XCTAssertLessThan(count, 5, "limit 5")"#
        )
    }
}
