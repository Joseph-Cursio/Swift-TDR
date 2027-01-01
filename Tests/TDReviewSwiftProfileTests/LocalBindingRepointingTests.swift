import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D12: a local that keeps its name while it takes the value another local had (swapped, taken
/// over, or shifted along a chain of renames) is another value, so an assertion on it is changed;
/// moving names along with their values, and any other new initializer, is not (#38).
@Suite("Re-pointed locals (D12)")
struct LocalBindingRepointingTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])
    private static let input = BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"])

    @Test("An assertion on a re-pointed local is changed", arguments: [
        ("let e = validate(s)\nlet w = lint(s)", "let e = lint(s)\nlet w = validate(s)", "e.isEmpty"),
        ("let e = validate(s)\nlet w = lint(s)", "let e = lint(s)", "e.isEmpty"),
        // `reload(x)` is not computed from `load(x)`.
        ("let w = load(x)\nlet e = reload(x)", "let e = load(x)", "e.isEmpty"),
        ("let a = load(x)\nlet e = parse(x)", "let e = load(x)\nlet c = parse(x)", "e.isEmpty"),
        ("let a = f(x)\nlet b = g(x)\nlet e = h(x)", "let a = g(x)\nlet b = h(x)\nlet e = f(x)", "e.isEmpty"),
        ("let (e, w) = split(x)", "let (w, e) = split(x)", "e.isEmpty"),
        // The other local has a new value, whichever is declared first.
        ("let a = f(x)\nlet e = g(x)", "let a = h(x)\nlet e = f(x)", "e.isEmpty"),
        ("let e = g(x)\nlet a = f(x)", "let e = f(x)\nlet a = h(x)", "e.isEmpty"),
        // Each name moves one step along a chain where one is computed from the other.
        ("let a = load(x)\nlet e = decode(a)", "let e = load(x)\nlet c = decode(e)", "e.isEmpty"),
        ("if true { }\nlet e = load(1)\nlet w = load(2)", "if true { }\nlet e = load(2)\nlet w = load(1)", "e.isEmpty"),
    ])
    func repointed(base: String, head: String, condition: String) throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare("\(base)\n#expect(\(condition))", "\(head)\n#expect(\(condition))"),
            .changed,
            reasons: ["condition changed"]
        )
        // With an expected literal the subject is no part of the signature, but the value is.
        BodyFixture.expectAssertive(
            try BodyFixture.compare("\(base)\n#expect(e.count == 10)", "\(head)\n#expect(e.count == 10)"),
            .changed,
            reasons: ["compared local has another value"]
        )
    }

    @Test("An assertion through a comparison local reads the re-pointed local in it")
    func comparisonLocal() throws {
        let check = "let ok = e.count == 0\n#expect(ok)"
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "let e = validate(s)\nlet w = lint(s)\n\(check)",
                "let e = lint(s)\nlet w = validate(s)\n\(check)"
            ),
            .changed,
            reasons: ["compared local has another value"]
        )
    }

    @Test("A case added in front, with the names renumbered, is stricter", arguments: [
        ("f(x)", "g(x)", "h(x)"), ("f(1)", "f(2)", "f(0)"),
    ])
    func caseInsertedInFront(first: String, second: String, added: String) throws {
        let comparison = try BodyFixture.compare(
            "let a = \(first)\nlet b = \(second)\n#expect(a.isA)\n#expect(b.isB)",
            "let a = \(added)\nlet b = \(first)\nlet c = \(second)\n#expect(a.isNew)\n#expect(b.isA)\n#expect(c.isB)"
        )
        #expect(comparison.kind == .assertive)
        #expect(comparison.direction == .stricter)
    }

    @Test("Names that move with their values are structural", arguments: [
        ("let a = load(x)\nlet b = parse(x)\n#expect(a < b)", "let b = load(x)\nlet c = parse(x)\n#expect(b < c)"),
        (
            "let a = load(x)\nlet b = parse(x)\n#expect(a == 1)\n#expect(b == 2)",
            "let b = load(x)\nlet c = parse(x)\n#expect(b == 1)\n#expect(c == 2)"
        ),
        ("let a = load(x)\nlet b = parse(x)\n#expect(a < b)", "let b = load(x)\nlet a = parse(x)\n#expect(b < a)"),
        (
            "let a = load(x)\nlet b = decode(a)\n#expect(b.ok)\n#expect(b.n == 1)",
            "let b = load(x)\nlet c = decode(b)\n#expect(c.ok)\n#expect(c.n == 1)"
        ),
        // One mention of a moved local or two, and a literal local or the literal, read the same.
        ("let a = f(x)\nlet b = g(x)\n#expect(a.x + a.y == 1)", "let b = f(x)\nlet c = g(x)\n#expect(b.sum == 1)"),
        ("let a = 5\nlet b = f(x)\n#expect(b == a)", "let a = f(x)\n#expect(a == 5)"),
        ("let a = load(x)\nlet b = parse(x)\n#expect(a.ok)", "let b = parse(x)\nlet a = load(x)\n#expect(a.ok)"),
        (
            "do { let x = f(a)\n#expect(x.ok) }\ndo { let x = g(a)\n#expect(x.fine) }",
            "do { let x = g(a)\n#expect(x.fine) }\ndo { let x = f(a)\n#expect(x.ok) }"
        ),
    ])
    func movedNames(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.structural)
    }

    @Test("A local that keeps its value stays paired beside one that moves to another name", arguments: [
        (
            "let s = make()\nlet a = make()\nlet b = log()\n#expect(s.n == 1)\n#expect(a.n == 2)",
            "let s = make()\nlet b = make()\nlet c = log()\n#expect(s.n == 1)\n#expect(b.n == 2)"
        ),
        (
            "do { let s = make()\n#expect(s.n == 1) }\ndo { let a = make()\nlet b = log()\n#expect(a.n == 2) }",
            "do { let s = make()\n#expect(s.n == 1) }\ndo { let b = make()\nlet c = log()\n#expect(b.n == 2) }"
        ),
        (
            "let s = make()\nlet a = make()\nlet b = log()\n#expect(s.n == 1)\n#expect(a.n == 2)",
            "let s = make()\nlet b = make()\nlet a = log()\n#expect(s.n == 1)\n#expect(b.n == 2)"
        ),
        // Of two equal bindings, the one in the same place is the one that stayed.
        (
            "do { let b = load(1)\nlet a = load(2)\n#expect(b.ok) }\ndo { let a = load(2)\n#expect(a.n == 3) }",
            "do { let u = load(1)\nlet a = load(2)\n#expect(u.ok) }\ndo { let b = load(2)\n#expect(b.n == 3) }"
        ),
        (
            "do { let a = load(2)\n#expect(a.n == 3) }\ndo { let b = load(1)\nlet a = load(2)\n#expect(b.ok) }",
            "do { let b = load(2)\n#expect(b.n == 3) }\ndo { let u = load(1)\nlet a = load(2)\n#expect(u.ok) }"
        ),
    ])
    func equalInitializers(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.structural)
    }

    @Test("Locals swapped in one block are seen beside a block that uses the same names", arguments: [
        ("loadOld()", "loadNew()", true), ("loadOld()", "loadNew()", false),
        ("load(1)", "load(2)", true), ("load(1)", "load(2)", false),
    ])
    func swappedInOneBlock(old: String, new: String, inFirst: Bool) throws {
        func block(_ first: String, _ second: String, _ check: String) -> String {
            "do { let old = \(first)\nlet new = \(second)\n#expect(\(check)) }"
        }
        let blocks = ["old.n == 1", "new.n == 2"].map { block(old, new, $0) }
        let swapped = ["old.n == 1", "new.n == 2"].map { block(new, old, $0) }
        let head = inFirst ? [swapped[0], blocks[1]] : [blocks[0], swapped[1]]
        BodyFixture.expectAssertive(
            try BodyFixture.compare(blocks.joined(separator: "\n"), head.joined(separator: "\n")),
            .changed,
            reasons: ["compared local has another value"]
        )
    }

    @Test("A new initializer no other local had keeps the name's pair", arguments: [
        ("let a = make(x)\nlet b = make(y)", "let a = build(x)\nlet b = build(y)"),
        ("let a = make(x)", "let a = makeUser(x)\nlet b = make(x)"),
        // A step was dropped: `a` was computed from the local whose value it has now.
        ("let raw = load(x)\nlet a = parse(raw)", "let a = load(x)"),
        // Two steps became one.
        ("let a = load(x)\nlet b = a.sorted()", "let a = load(x).sorted()"),
        // Two helpers became one: `b` still has its value under its own name.
        ("let a = makeSimple()\nlet b = makeUser()", "let a = makeUser()\nlet b = makeUser()"),
    ])
    func otherInitializers(base: String, head: String) throws {
        #expect(try BodyFixture.compare("\(base)\n#expect(a.ok)", "\(head)\n#expect(a.ok)") == Self.structural)
        #expect(try BodyFixture.compare("\(base)\n#expect(a.n == 1)", "\(head)\n#expect(a.n == 1)") == Self.structural)
    }

    @Test("Shifted literals are an input change, not a re-pointed local", arguments: [
        ("let a = make(1)\nlet b = make(2)\n#expect(a.ok)", "let a = make(2)\nlet b = make(3)\n#expect(a.ok)"),
        (
            "let a = make(1)\nlet b = make(2)\nlet c = make(3)\n#expect(b.ok)",
            "let a = make(2)\nlet b = make(3)\nlet c = make(4)\n#expect(b.ok)"
        ),
        ("let a = [1, 2]\nlet b = [3]\n#expect(join(a, b).ok)", "let a = [3]\nlet b = [1, 2]\n#expect(join(a, b).ok)"),
        ("let w = 3\nlet h = 4\n#expect(Box(w, h).fits)", "let w = 4\nlet h = 3\n#expect(Box(w, h).fits)"),
    ])
    func shiftedLiterals(base: String, head: String) throws {
        #expect(try BodyFixture.compare(base, head) == Self.input)
    }
}
