import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D12: a re-pointed local is followed through the locals computed from it, and D13: a name that has another single
/// literal is an input change, unless the uses moved with the values.
@Suite("Locals computed from re-pointed ones, and shifted literals (D12, D13)")
struct LocalBindingFollowingTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])
    private static let input = BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"])
    private static let loads = "let a = load(1)\nlet b = load(2)\n"
    private static let swapped = "let a = load(2)\nlet b = load(1)\n"

    @Test("An assertion on a local computed from two that swapped values is changed", arguments: [
        "let r = merge(a, b)",
        "let m = merge(a, b)\nlet r = m.sorted()",
        // However long the chain is.
        "let m = merge(a, b)\nlet n = f(m)\nlet o = g(n)\nlet p = h(o)\nlet q = i(p)\nlet r = j(q)",
        "let r = render(a)",
    ])
    func followed(steps: String) throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "\(Self.loads)\(steps)\n#expect(r.isEmpty)", "\(Self.swapped)\(steps)\n#expect(r.isEmpty)"
            ),
            .changed,
            reasons: ["condition changed"]
        )
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "\(Self.loads)\(steps)\n#expect(r.n == 1)", "\(Self.swapped)\(steps)\n#expect(r.n == 1)"
            ),
            .changed,
            reasons: ["compared local has another value"]
        )
    }

    @Test("A loop over a collection computed from swapped locals is followed too")
    func followedIntoLoop() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "\(Self.loads)for x in merge(a, b) { #expect(x.ok) }",
                "\(Self.swapped)for x in merge(a, b) { #expect(x.ok) }"
            ),
            .changed
        )
    }

    @Test("A local that stands for the same after the swap is structural", arguments: [
        ("let r = merge(a, b)", "let r = merge(b, a)"),
        ("let m = merge(a, b)\nlet r = m.sorted()", "let m = merge(b, a)\nlet r = m.sorted()"),
        ("let m = merge(a, b)\nlet r = m.sorted()", "let r = merge(b, a).sorted()"),
        // Computed from neither.
        ("let r = load(3)", "let r = load(3)"),
        // A new initializer that no longer uses them is a new initializer, as without the swap.
        ("let r = merge(a, b)", "let r = other()"),
    ])
    func sameAfterSwap(base: String, head: String) throws {
        for check in ["#expect(r.isEmpty)", "#expect(r.n == 1)"] {
            let comparison = try BodyFixture.compare(
                "\(Self.loads)\(base)\n\(check)", "\(Self.swapped)\(head)\n\(check)"
            )
            #expect(comparison.kind != .assertive)
        }
    }

    @Test("The value a computed local lost, asserted on under a new name, is only an added assertion")
    func addedLocalTakesTheValue() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "\(Self.loads)let r = merge(a, b)\n#expect(r.ok)",
                "\(Self.swapped)let r = merge(a, b)\nlet w = merge(b, a)\n#expect(w.ok)\n#expect(r.ok)"
            ),
            .stricter
        )
    }

    @Test("A kept name with another literal is an input change when its use stayed", arguments: [
        ("let a = 1\nlet b = 2\n#expect(f(b).ok)", "let b = 1\nlet c = 2\n#expect(f(b).ok)"),
        ("let a = 1\nlet b = 2\nsut.load(b)\n#expect(sut.ok)", "let b = 1\nlet c = 2\nsut.load(b)\n#expect(sut.ok)"),
        ("let a = 1\nlet b = 2\nload(a, b)\n#expect(sut.ok)", "let b = 1\nlet a = 2\nload(a, b)\n#expect(sut.ok)"),
        ("start(1)\nlet n = 2\nload(n)\n#expect(sut.ok)", "let n = 1\nstart(2)\nload(n)\n#expect(sut.ok)"),
    ])
    func shiftedLiteralInUse(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.input)
    }

    @Test("Literal locals whose uses moved with their values are structural", arguments: [
        (
            "let a = 1\nlet b = 2\nsut.load(a)\nsut.save(b)\n#expect(sut.ok)",
            "let b = 1\nlet c = 2\nsut.load(b)\nsut.save(c)\n#expect(sut.ok)"
        ),
        ("let a = 1\nlet b = 2\n#expect(f(a))\n#expect(g(b))", "let b = 1\nlet c = 2\n#expect(f(b))\n#expect(g(c))"),
        // One more use, or one use written out, is no other value.
        ("let a = 1\nlet b = 2\n#expect(f(a, b))", "let b = 1\nlet c = 2\nprint(c)\n#expect(f(b, c))"),
        ("let a = 1\nlet b = 2\n#expect(f(a, b))", "let b = 1\nlet c = 2\nprint(b)\n#expect(f(b, c))"),
        // A use in a message doesn't count.
        (
            "let a = 1\nlet b = 2\n#expect(f(a), \"\\(b)\")",
            "let b = 1\nlet c = 2\n#expect(f(b), \"\\(b)\")"
        ),
    ])
    func literalsMovedWithUses(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.structural)
    }

    @Test("A new local that takes the old literal is no move: the kept name has another input")
    func newLocalTakesTheLiteral() throws {
        #expect(try BodyFixture.compare(
            "let id = \"a\"\nlet s = Store([\"a\"])\n#expect(s.contains(id))",
            "let other = \"a\"\nlet id = \"b\"\nlet s = Store([other, id])\n#expect(s.contains(id))"
        ) == Self.input)
        // Nor when the kept name's own literal is gone.
        #expect(try BodyFixture.compare(
            "let a = 1\nlet b = 2\nload(b)\n#expect(f(b).ok)", "let b = 1\nload(2)\nload(b)\n#expect(f(b).ok)"
        ) == Self.input)
    }

    @Test("Expected values are no input, so assertions reordered with renumbered ones are structural", arguments: [
        (
            "let e1 = 1\n#expect(u.count == e1)\nlet e2 = \"ann\"\n#expect(u.name == e2)",
            "let e1 = \"ann\"\n#expect(u.name == e1)\nlet e2 = 1\n#expect(u.count == e2)"
        ),
        (
            "let t = 0.1\nXCTAssertEqual(u.x, 2, accuracy: t)\nlet s = 0.5\nXCTAssertEqual(u.y, 3, accuracy: s)",
            "let t = 0.5\nXCTAssertEqual(u.y, 3, accuracy: t)\nlet s = 0.1\nXCTAssertEqual(u.x, 2, accuracy: s)"
        ),
    ])
    func reorderedExpectedValues(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.structural)
    }

    @Test("Blocks that reuse one name read as before", arguments: [
        (
            "do { let n = 1\nf(n) }\ndo { let n = 2\nf(n) }\n#expect(ok)",
            "do { let m = 1\nf(m) }\ndo { let n = 2\nf(n) }\n#expect(ok)", true
        ),
        (
            "do { let n = 1\nf(n) }\ndo { let n = 2\nf(n) }\n#expect(ok)",
            "do { let n = 2\nf(n) }\ndo { let n = 1\nf(n) }\n#expect(ok)", false
        ),
    ])
    func reusedNames(base: String, head: String, isStructural: Bool) throws {
        #expect(try BodyFixture.compare(base, head) == (isStructural ? Self.structural : Self.input))
    }
}
