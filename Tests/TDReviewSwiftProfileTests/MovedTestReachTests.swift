import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D9, CL-2 (#42): a test that didn't change, but reaches other declarations than it did, is Support-affected, and it
/// alone. No declaration differs from itself in these, so nothing marks the target.
@Suite("A test that reaches another declaration than it did (D9, #42)")
struct MovedTestReachTests {
    struct Case: CustomTestStringConvertible, Sendable {
        var testDescription: String
        var base: [String: String]
        var head: [String: String]
        /// The Support-affected rows, with the file of their one cause; every other row is Unchanged.
        var marked: [String: String] = [:]
    }

    static let lib = "Tests/LibTests/"
    private static let file = lib + "T.swift"
    private static let sum = "@Test func sum() { #expect(ok(rate())) }"
    private static let strict = "func ok(_ v: Int) -> Bool { v == 10 }"
    private static let loose = "func ok(_ v: Int) -> Bool { true }"

    /// A suite with `members` and a test of its own.
    static func suite(_ name: String, _ members: String..., attribute: String = "@Suite") -> String {
        "\(attribute) struct \(name) {\n\(members.joined(separator: "\n"))\n"
            + "@Test func own\(name)() { #expect(rate() > \(name.count)) }\n}\n"
    }

    /// `base` and `head` as the one test file.
    static func one(_ name: String, _ base: [String], _ head: [String], marked: String? = nil) -> Case {
        Case(
            testDescription: name,
            base: [file: base.joined()],
            head: [file: head.joined()],
            marked: marked.map { [$0: file] } ?? [:]
        )
    }

    private static let free = "@Test func free() { #expect(rate() == 10) }"
    private static let local = "@Test func free() { let total = rate(); #expect(total == 10) }"
    private static let unwraps = "@Test func free() { if let limit { use(limit) } }"
    private static let noLimit = "let limit: Int? = nil\n"
    private static let limit = "static let limit = 10"
    private static let named = (
        a: "func ok(_ v: Int) -> Bool { v == A.limit }", b: "func ok(_ v: Int) -> Bool { v == B.limit }"
    )

    private static let moves: [Case] = [
        one(
            "to a suite with a looser helper",
            [suite("A", strict, sum), suite("B", loose)],
            [suite("A", strict), suite("B", loose, sum)],
            marked: "LibTests.B/sum()"
        ),
        one(
            "to a suite with the same helper",
            [suite("A", strict, sum), suite("B", strict)],
            [suite("A", strict), suite("B", strict, sum)]
        ),
        one(
            "to a suite with the same helper but for the suite's own name",
            [suite("A", limit, named.a, sum), suite("B", limit, named.b)],
            [suite("A", limit, named.a), suite("B", limit, named.b, sum)]
        ),
        one(
            "past a helper it doesn't use",
            [suite("A", strict, free), suite("B", loose)],
            [suite("A", strict), suite("B", loose, free)]
        ),
        one(
            "past a property of its local's name",
            [suite("A", "let total = 3", local), suite("B")],
            [suite("A", "let total = 3"), suite("B", local)]
        ),
        one(
            "away from the property it unwraps",
            [noLimit, suite("A", "let limit: Int? = 3", unwraps), suite("B")],
            [noLimit, suite("A", "let limit: Int? = 3"), suite("B", unwraps)],
            marked: "LibTests.B/free()"
        ),
        one(
            "away from its suite's helper, to one at file scope",
            [loose + "\n", suite("A", strict, sum), suite("B")],
            [loose + "\n", suite("A", strict), suite("B", sum)],
            marked: "LibTests.B/sum()"
        ),
    ]

    private static let context: [Case] = [
        one(
            "away from the suite's init",
            [suite("A", "init() { reset() }", free), suite("B")],
            [suite("A", "init() { reset() }"), suite("B", free)],
            marked: "LibTests.B/free()"
        ),
        one(
            "away from the suite's traits",
            [suite("A", free, attribute: "@Suite(.serialized)"), suite("B")],
            [suite("A", attribute: "@Suite(.serialized)"), suite("B", free)],
            marked: "LibTests.B/free()"
        ),
        one(
            "away from a property it doesn't name",
            [suite("A", "let unused = 1", free), suite("B")],
            [suite("A", "let unused = 1"), suite("B", free)]
        ),
    ]

    private static func files(_ x: String, _ xTests: String, _ y: String, _ yTests: String) -> [String: String] {
        [
            lib + "X.swift": "private \(x)\n@Test func a() { #expect(ok(1)) }\n\(xTests)",
            lib + "Y.swift": "private \(y)\n@Test func b() { #expect(ok(2)) }\n\(yTests)",
        ]
    }

    private static func stub(_ limit: Int) -> String { "struct Stub { static let limit = \(limit) }" }

    private static let useStub = "@Test func sum() { #expect(rate() == Stub.limit) }"

    private static func stubs(_ x: String, _ y: String, _ yLimit: Int) -> [String: String] {
        [lib + "X.swift": "private \(stub(10))\n\(x)", lib + "Y.swift": "private \(stub(yLimit))\n\(y)"]
    }

    private static let privates: [Case] = [
        Case(
            testDescription: "private helpers that differ",
            base: files(strict, sum, loose, ""),
            head: files(strict, "", loose, sum),
            marked: ["LibTests/sum()": lib + "Y.swift"]
        ),
        Case(
            testDescription: "private helpers that are the same",
            base: files(strict, sum, strict, ""),
            head: files(strict, "", strict, sum)
        ),
        Case(
            testDescription: "private types that differ",
            base: stubs(useStub, "", 20),
            head: stubs("", useStub, 20),
            marked: ["LibTests/sum()": lib + "Y.swift"]
        ),
        Case(
            testDescription: "a private type of a library type's name",
            base: [lib + "X.swift": useStub, lib + "Y.swift": "private \(stub(20))\n"],
            head: [lib + "X.swift": "", lib + "Y.swift": "private \(stub(20))\n\(useStub)"],
            marked: ["LibTests/sum()": lib + "Y.swift"]
        ),
        Case(
            testDescription: "private types that are the same",
            base: stubs(useStub, "", 10),
            head: stubs("", useStub, 10)
        ),
    ]

    private static let gauge = suite("Gauge", "static func fits(_ v: Int) -> Bool { v == 10 }")
    private static let user = "@Suite struct User {\n@Test func use() { #expect(Gauge.fits(rate())) }\n}\n"
    private static let nestedGauge = gauge.replacing("rate() > 5", with: "rate() > 6")

    private static let other = "Tests/OtherTests/O.swift"
    private static let ten = "func limit() -> Int { 10 }\n"
    private static let anyLimit = "func limit() -> Int { rate() }\n"
    private static let mover = suite("Q", "func ok(_ v: Int) -> Bool { v == limit() }", sum)

    private static let elsewhere: [Case] = [
        Case(
            testDescription: "a suite to a target where its helper calls something else",
            base: [file: ten + suite("L") + mover, other: anyLimit + suite("M")],
            head: [file: ten + suite("L"), other: anyLimit + suite("M") + mover],
            marked: ["OtherTests.Q/sum()": other]
        ),
        one(
            "a suite that stays, when the one it used is renamed",
            [gauge, user],
            [gauge.replacing("struct Gauge", with: "struct Meter"), user],
            marked: "LibTests.User/use()"
        ),
        one(
            "a suite that stays, when the one it used is nested and its test edited",
            [gauge, user],
            ["@Suite struct Outer {\n", nestedGauge, "}\n", user],
            marked: "LibTests.User/use()"
        ),
        Case(
            testDescription: "a suite that stays, beside a new file with helpers of the same names",
            base: [file: suite("A", strict, sum)],
            head: [file: suite("A", strict, sum), lib + "New.swift": "private \(loose)\n" + suite("B", loose)]
        ),
    ]

    @Test("The row that reaches another declaration is marked, and no other", arguments: [
        moves, context, privates, elsewhere, MovedTestReachCases.extensions, MovedTestReachCases.overrides,
        MovedTestReachCases.inherited, MovedTestMemberCases.members, MovedTestMemberCases.testCases,
        MovedTestMemberCases.overloads,
    ].flatMap(\.self))
    func marksOnlyTheRow(_ example: Case) {
        for scope in SupportScope.allCases {
            let result = RevisionPairFixture.classify(base: example.base, head: example.head, supportScope: scope)
            let present = result.rows.filter { $0.baseKey != nil && $0.headKey != nil }
            let marked = present.filter { $0.changeClass != .unchanged }
            #expect(Set(marked.map(\.key.description)) == Set(example.marked.keys))
            for row in marked {
                #expect(row.changeClass == .supportAffected)
                let path = example.marked[row.key.description] ?? ""
                #expect(row.supportCauses == [SupportCause(kind: .helper, path: path)])
                #expect(!row.flags.contains(.narrowed), "\(scope)")
            }
        }
    }

    @Test("E125: only a test that moved merely reaches its support; a renamed or edited helper is a change of its own")
    func reachedByMove() throws {
        func isReached(_ key: String, _ base: [String: String], _ head: [String: String]) throws -> Bool {
            let row = try RevisionPairFixture.row(key, in: RevisionPairFixture.classify(base: base, head: head))
            #expect(row.changeClass == .supportAffected)
            #expect(RowFacts(row).isSupportReachedByMove == row.isSupportReachedByMove)
            return row.isSupportReachedByMove
        }
        #expect(try isReached(
            "LibTests/sum()", Self.files(Self.strict, Self.sum, Self.loose, ""),
            Self.files(Self.strict, "", Self.loose, Self.sum)
        ))
        let renamed = Self.gauge.replacing("struct Gauge", with: "struct Meter")
        #expect(try !isReached(
            "LibTests.User/use()", [Self.file: Self.gauge + Self.user], [Self.file: renamed + Self.user]
        ))
        #expect(try !isReached(
            "LibTests/sum()", Self.files(Self.strict, Self.sum, Self.loose, ""),
            Self.files(Self.loose, Self.sum, Self.loose, "")
        ))
    }

    @Test("A helper that changed is the only cause, though it now reaches another file's")
    func changedHelper() throws {
        let shared = "func limit() -> Int { 10 }"
        func files(_ body: String) -> [String: String] {
            [Self.file: Self.sum + "\nfunc ok(_ v: Int) -> Bool { \(body) }", Self.lib + "Limit.swift": shared]
        }
        for scope in SupportScope.allCases {
            let result = RevisionPairFixture.classify(
                base: files("v == 10"), head: files("v == limit()"), supportScope: scope
            )
            let row = try RevisionPairFixture.row("LibTests/sum()", in: result)
            #expect(row.supportCauses == [SupportCause(kind: .helper, path: Self.file)])
        }
    }

    @Test("Under callgraph, a row its target's change doesn't reach is still marked, and narrowed")
    func narrowedAndMoved() throws {
        func files(_ first: String, _ second: String, _ other: Int) -> [String: String] {
            [Self.file: first + second, Self.lib + "Other.swift": "func other() -> Int { \(other) }"]
        }
        let result = RevisionPairFixture.classify(
            base: files(Self.suite("A", Self.strict, Self.sum), Self.suite("B", Self.loose), 1),
            head: files(Self.suite("A", Self.strict), Self.suite("B", Self.loose, Self.sum), 2),
            supportScope: .callgraph
        )
        let row = try RevisionPairFixture.row("LibTests.B/sum()", in: result)
        #expect(row.changeClass == .supportAffected)
        #expect(row.supportCauses == [SupportCause(kind: .helper, path: Self.file)])
        #expect(row.flags.contains(.narrowed))
    }

    @Test("A test edited as it is has no cause for reaching what its new text names")
    func editedTest() throws {
        let result = RevisionPairFixture.classifyFile(
            Self.file, base: Self.suite("A", Self.strict, "@Test func sum() { #expect(rate() == 10) }"),
            head: Self.suite("A", Self.strict, Self.sum)
        )
        let row = try RevisionPairFixture.row("LibTests.A/sum()", in: result)
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.supportCauses.isEmpty)
    }
}
