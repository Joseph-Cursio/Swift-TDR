import RevidCore
@testable import RevidSwiftProfile
import Testing

/// D12: a local that keeps its name while its initializer calls another function of the package stands for something
/// else, unless that function is the old one renamed.
@Suite("Locals computed by another function (D12)")
struct OtherFunctionTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])
    private static let both = "func validate(_ s: String) -> [E] { [] }\nfunc lint(_ s: String) -> [E] { [] }"

    /// Compares two bodies in a package whose other file reads `declared` at base and `declaredAtHead` at head.
    private static func compare(
        _ base: String, _ head: String, declared: String, declaredAtHead: String? = nil
    ) throws -> BodyComparison {
        let path = "Sources/Ledger/Ledger.swift"
        let comparator = SwiftBodyComparator(
            base: [SourceFile(path: path, contents: declared)],
            head: [SourceFile(path: path, contents: declaredAtHead ?? declared)]
        )
        return comparator.compare(base: try BodyFixture.swiftTesting(base), head: try BodyFixture.swiftTesting(head))
    }

    @Test("Calling another function that was there all along is changed", arguments: [
        ("validate(s)", "lint(s)", both),
        ("validate(s).sorted()", "lint(s).sorted()", both),
        ("validate(s)", "strict(lint(s))", both),
        ("Checker().validate(s)", "Checker().lint(s)", "struct Checker {\n\(both)\n}"),
        ("report.errors", "report.warnings", "struct Report { var errors: [E]\nlet warnings: [E] }"),
        ("OldLedger(s)", "NewLedger(s)", "struct OldLedger { }\nfinal class NewLedger { }"),
        ("OldLedger.make(s)", "NewLedger.make(s)", "struct OldLedger { }\nfinal class NewLedger { }"),
        ("Shape.circle(s)", "Shape.square(s)", "enum Shape { case circle(Int), square(Int) }"),
        ("Shape.circle(s)", "Shape.square(s)", "enum Shape {\ncase circle(Int),\nsquare(Int)\n}"),
        ("s.map { validate($0) }", "s.map { lint($0) }", both),
        ("load(s, from: t) { $0 }", "read(s) { $0 }", """
        func load(_ s: S, limit: Int = 1, from: T, then: (S) -> S) { }
        func read(_ s: S, then: (S) -> S) { }
        """),
    ])
    func otherFunction(base: String, head: String, declared: String) throws {
        BodyFixture.expectAssertive(
            try Self.compare(
                "let e = \(base)\n#expect(e.isEmpty)", "let e = \(head)\n#expect(e.isEmpty)", declared: declared
            ),
            .changed,
            reasons: ["condition changed"]
        )
        BodyFixture.expectAssertive(
            try Self.compare(
                "let e = \(base)\n#expect(e.n == 1)", "let e = \(head)\n#expect(e.n == 1)", declared: declared
            ),
            .changed,
            reasons: ["compared local has another value"]
        )
        // Through a later local, and in a loop.
        BodyFixture.expectAssertive(
            try Self.compare(
                "let e = \(base)\nlet r = f(e)\n#expect(r.ok)", "let e = \(head)\nlet r = f(e)\n#expect(r.ok)",
                declared: declared
            ),
            .changed
        )
        BodyFixture.expectAssertive(
            try Self.compare(
                "for x in \(base) { #expect(x.ok) }", "for x in \(head) { #expect(x.ok) }", declared: declared
            ),
            .changed
        )
        // With no package known, and when no assertion reads the local, it is as before.
        #expect(try BodyFixture.compare(
            "let e = \(base)\n#expect(e.isEmpty)", "let e = \(head)\n#expect(e.isEmpty)"
        ) == Self.structural)
        #expect(try Self.compare(
            "let e = \(base)\nlog(\"\\(e)\")\n#expect(ok)", "let e = \(head)\nlog(\"\\(e)\")\n#expect(ok)",
            declared: declared
        ) == Self.structural)
    }

    @Test("A suite's own helpers count, private or not")
    func suiteHelpers() throws {
        let suite = "@Suite struct T {\nprivate func a(_ s: S) -> E { s.e }\nprivate func b(_ s: S) -> E { s.f }"
        func file(_ call: String) -> SourceFile {
            let test = "@Test func t() { let e = \(call)(s)\n#expect(e.ok) }"
            return SourceFile(path: BodyFixture.file, contents: "\(suite)\n\(test)\n}")
        }
        let comparison = SwiftBodyComparator(base: [file("a")], head: [file("b")]).compare(
            base: try BodyFixture.entry(file("a").contents), head: try BodyFixture.entry(file("b").contents)
        )
        BodyFixture.expectAssertive(comparison, .changed)
    }

    @Test("A suite's static helpers count when called on Self")
    func staticSuiteHelpers() throws {
        let suite = "static func good(_ s: S) -> E { s.e }\nstatic func bad(_ s: S) -> E { s.f }"
        func compare(_ base: String, _ head: String, declared: String) throws -> BodyComparison {
            let files = [SourceFile(path: BodyFixture.file, contents: declared)]
            return SwiftBodyComparator(base: files, head: files).compare(
                base: try BodyFixture.swiftTesting("let e = \(base)(s)\n#expect(e.n == 0)"),
                head: try BodyFixture.swiftTesting("let e = \(head)(s)\n#expect(e.n == 0)")
            )
        }
        BodyFixture.expectAssertive(
            try compare("Self.good", "Self.bad", declared: "@Suite struct T {\n\(suite)\n}"), .changed
        )
        // A function outside any type is no member of the suite, and nor is production's of another type.
        #expect(try compare("Self.good", "Self.bad", declared: suite) == Self.structural)
        #expect(try Self.compare(
            "let e = Self.good(s)\n#expect(e.n == 0)", "let e = Self.bad(s)\n#expect(e.n == 0)",
            declared: "struct Checker {\n\(suite)\n}"
        ) == Self.structural)
    }

    private static let makers = """
    struct User { static func sample() -> Self? { nil } }
    struct Store<Item> { }
    func makeUser(name: String = "ann") -> User { User(name: name) }
    func findUser(name: String) -> User? { nil }
    func makeStore() async throws -> Ledger.Store<Int> { Store(items: []) }
    func makeBoth() -> (user: User, store: Store<Int>) { (User(), Store()) }
    func makeUsers() -> [User] { [] }
    """

    @Test("A constructor and a helper that returns its type make the same thing, either way round", arguments: [
        ("let u = User(name: \"ann\")", "let u = makeUser(name: \"ann\")"),
        ("let u = User(name: \"ann\")", "let u = findUser(name: \"ann\")!"),
        ("let u = Store(items: [\"a\"])", "let u = try await makeStore()"),
        ("let u = Store<Int>(items: [\"a\"])", "let u = try await makeStore()"),
        ("let u = Store(User(name: \"ann\"))", "let (_, u) = makeBoth()"),
        // The asserted function is the same; only what it is given is made another way.
        ("let v = User(name: \"ann\")\nlet u = lint(v.name)", "let v = makeUser(name: \"ann\")\nlet u = lint(v.name)"),
    ])
    func constructorOrHelper(one: String, other: String) throws {
        let declared = "\(Self.makers)\n\(Self.both)"
        for check in ["#expect(u.isEmpty)", "#expect(u.age == 30)"] {
            for (base, head) in [(one, other), (other, one)] {
                let comparison = try Self.compare("\(base)\n\(check)", "\(head)\n\(check)", declared: declared)
                #expect(comparison.kind != .assertive, "\(base) → \(head)")
            }
        }
    }

    @Test("Another function is changed whatever it returns, and whatever else is made another way", arguments: [
        ("let u = makeUser()", "let u = User.sample()"),
        ("let u = User()", "let u = makeUsers()"),
        ("let u = Store()", "let u = makeUser()"),
        ("let u = validate(User())", "let u = lint(makeUser())"),
        ("let u = Store.first(s)", "let u = makeStore()"),
    ])
    func stillAnotherFunction(one: String, other: String) throws {
        let declared = "\(Self.makers)\n\(Self.both)\nextension Store { static func first(_ s: S) -> User? { nil } }"
        for (base, head) in [(one, other), (other, one)] {
            BodyFixture.expectAssertive(
                try Self.compare("\(base)\n#expect(u.ok)", "\(head)\n#expect(u.ok)", declared: declared), .changed
            )
        }
    }

    @Test("A renamed helper is structural", arguments: [
        ("validate(s)", "lint(s)", "func validate() { }", "func lint() { }"),
        // The old name is gone, or the new one is new, whatever else is there.
        ("validate(s)", "lint(s)", both, "func lint() { }"),
        ("validate(s)", "lint(s)", "func validate() { }", both),
        // An unrelated type has a method of the old name, or of the new one.
        (
            "checker.validate(s)", "checker.lint(s)",
            "struct Checker { func validate() { } }\nstruct Form { func validate() { }\nfunc lint() { } }",
            "struct Checker { func lint() { } }\nstruct Form { func validate() { }\nfunc lint() { } }"
        ),
        ("Old(s)", "New(s)", "struct Old { }\nstruct Other { }", "struct New { }\nstruct Other { }"),
        ("shape.old", "shape.new", "enum E { case old, x }", "enum E { case new, x }"),
        // Of a helper and what it returns, one is renamed.
        (
            "validate(s).errors", "lint(s).issues",
            "\(both)\nstruct R { var errors: Int }", "\(both)\nstruct R { var issues: Int }"
        ),
    ])
    func renamedHelper(base: String, head: String, declared: String, declaredAtHead: String) throws {
        for check in ["#expect(e.isEmpty)", "#expect(e.n == 1)"] {
            #expect(try Self.compare(
                "let e = \(base)\n\(check)", "let e = \(head)\n\(check)",
                declared: declared, declaredAtHead: declaredAtHead
            ) == Self.structural)
        }
    }

    @Test("A call that is only added or dropped, or that the package doesn't declare, is structural", arguments: [
        ("let e = validate(s)", "let e = lint(validate(s))", both),
        ("let e = lint(validate(s))", "let e = validate(s)", both),
        ("let raw = validate(s)\nlet e = lint(raw)", "let e = validate(s)", both),
        ("let raw = validate(s)\nlet e = lint(raw)", "let e = lint(validate(s))", both),
        ("let e = validate(s)", "let e = lint(s)", "func validate() { }"),
        ("let e = validate(s)", "let e = lint(s)", "func lint() { }"),
        ("let e = validate(s)", "let e = lint(s)", "// func validate, lint\nlet x = validate(lint)"),
        // Each of these means another declaration than the package's of its name: a private one, a case without
        // values, a property or a method of another type or with other labels, a method without its receiver.
        ("let e = v.old()", "let e = v.new()", "struct V { private func old() { }\nfunc new() { } }"),
        ("let e = v.old()", "let e = v.new()", "private extension V { func old() { }\nfunc new() { } }"),
        ("let e = v.old()", "let e = v.new()", "enum V { case old, new }"),
        ("let e = v.old()", "let e = v.new()", "struct V { var old: Int\nvar new: Int }"),
        ("let e = V.old(s)", "let e = V.new(s)", "enum W { static func old(_ s: S) { }\nstatic func new(_ s: S) { } }"),
        ("let e = v.old(s)", "let e = v.new(s)", "struct V { func old(from s: S) { }\nfunc new(_ s: S) { } }"),
        ("let e = validate(s)", "let e = lint(s)", "struct Checker {\n\(both)\n}"),
        ("let e = Old(s)", "let e = New(s)", "struct Checker { struct Old { }\nstruct New { } }"),
        // Nor is a method called as a function, or an extended type.
        ("let e = String(s)", "let e = Int(s)", "extension String { }\nextension Int { }"),
        ("let e = s.first", "let e = s.last", "func first() { }\nfunc last() { }"),
        // The same function, called another way.
        ("let e = validate(s)", "let e = Checker.validate(s)", "struct Checker {\n\(both)\n}"),
        // Another argument is another expression, not another function.
        ("let e = validate(s)", "let e = validate(t)", both),
        // A local function is read as a local.
        ("func validate() { }\nlet e = validate()", "func lint() { }\nlet e = lint()", both),
    ])
    func noOtherFunction(base: String, head: String, declared: String) throws {
        #expect(try Self.compare("\(base)\n#expect(e.isEmpty)", "\(head)\n#expect(e.isEmpty)", declared: declared)
            == Self.structural)
    }

    @Test("The old value asserted on under a new name is only an added assertion")
    func addedLocalTakesTheValue() throws {
        BodyFixture.expectAssertive(
            try Self.compare(
                "let e = validate(s)\n#expect(e.isEmpty)",
                "let e = lint(s)\n#expect(e.isEmpty)\nlet v = validate(s)\n#expect(v.isEmpty)",
                declared: Self.both
            ),
            .stricter
        )
    }

    @Test("The package's functions are read from its commits, wherever they are declared")
    func readFromCommits() throws {
        let fixture = try PackageRepositoryFixture()
        defer { fixture.remove() }
        func test(_ call: String) -> String {
            "import Testing\n@Test func total() { let e = \(call)(s)\n#expect(e.isEmpty) }\n"
        }
        try fixture.write("Package.swift", "// swift-tools-version: 6.0\n")
        try fixture.write("Sources/Ledger/Validate.swift", "public func validate(_ s: Int) -> [Int] { [] }\n")
        try fixture.write("Tests/LedgerTests/Helpers.swift", "func lint(_ s: Int) -> [Int] { [] }\n")
        try fixture.write("Tests/LedgerTests/T.swift", test("validate"))
        let base = try fixture.commit("base")
        try fixture.write("Tests/LedgerTests/T.swift", test("lint"))
        let head = try fixture.commit("another function")
        try fixture.write("Tests/LedgerTests/T.swift", test("audit"))
        try fixture.write("Tests/LedgerTests/Helpers.swift", "func audit(_ s: Int) -> [Int] { [] }\n")
        let renamed = try fixture.commit("renamed helper")
        func change(_ base: String, _ head: String) throws -> ChangeClass? {
            try SwiftClassification.classify(
                repository: fixture.repository, base: base, head: head, packagePrefix: ""
            ).rows.first?.changeClass
        }
        #expect(try change(base, head) == .modifiedAssertive)
        #expect(try change(head, renamed) == .modifiedStructural)
    }

    @Test("The package's files are not read when no local calls another function")
    func readsNothingWithoutACandidate() throws {
        let comparator = SwiftBodyComparator(declarations: PackageDeclarations {
            Issue.record("read the package")
            return ([], [])
        })
        for (base, head) in [
            ("let e = validate(s)\n#expect(e.isEmpty)", "let e = validate(t)\n#expect(e.count == 1)"),
            ("let e = validate(s)\n#expect(e.isEmpty)", "let w = lint(s)\n#expect(w.isEmpty)"),
            ("let e = validate(s)\n#expect(e.isEmpty)", "let e = validate(s).sorted()\n#expect(e.isEmpty)"),
            ("#expect(validate(s).isEmpty)", "#expect(lint(s).isEmpty)"),
        ] {
            _ = comparator.compare(base: try BodyFixture.swiftTesting(base), head: try BodyFixture.swiftTesting(head))
        }
    }

    @Test("Files that can't be read are an error, not an answer")
    func failureIsKept() throws {
        struct Unreadable: Error { }
        let declarations = PackageDeclarations { throw Unreadable() }
        try declarations.checkLoaded()
        _ = SwiftBodyComparator(declarations: declarations).compare(
            base: try BodyFixture.swiftTesting("let e = validate(s)\n#expect(e.ok)"),
            head: try BodyFixture.swiftTesting("let e = lint(s)\n#expect(e.ok)")
        )
        #expect(throws: Unreadable.self) { try declarations.checkLoaded() }
    }
}
