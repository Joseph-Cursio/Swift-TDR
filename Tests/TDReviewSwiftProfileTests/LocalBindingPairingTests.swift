import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// D12 binding pairing: the profile records each local binding and writes every use of a local
/// as a placeholder; the comparator pairs base and head bindings (by name, then by identical
/// definition) and inlines only the bindings it cannot pair.
@Suite("Local binding pairing (D12)")
struct LocalBindingPairingTests {
    private static let structural = BodyComparison(kind: .structural, direction: nil, reasons: [])
    private static let input = BodyComparison(kind: .input, direction: nil, reasons: ["literal input changed"])

    // MARK: Structural edits

    @Test("Renaming a local is structural")
    func renamedLocal() throws {
        #expect(try BodyFixture.compare(
            "let issues = lint()\n#expect(issues.isEmpty)",
            "let findings = lint()\n#expect(findings.isEmpty)"
        ) == Self.structural)
    }

    @Test("Inserting an unrelated local before the assertion is structural")
    func insertedLocal() throws {
        #expect(try BodyFixture.compare(
            "let issues = lint()\n#expect(issues.isEmpty)",
            "let log = Logger()\nlet issues = lint()\n#expect(issues.isEmpty)"
        ) == Self.structural)
    }

    @Test("Extracting a literal-bearing call into a local is structural")
    func extractedLocal() throws {
        #expect(try BodyFixture.compare(
            #"#expect(lint("x", limit: 3).isEmpty)"#,
            #"let issues = lint("x", limit: 3)"# + "\n#expect(issues.isEmpty)"
        ) == Self.structural)
        #expect(try BodyFixture.compare(
            "#expect(try parse(1) == decode(2))",
            "let parsed = try parse(1)\n#expect(parsed == decode(2))"
        ) == Self.structural)
    }

    @Test("Inlining a local is structural")
    func inlinedLocal() throws {
        #expect(try BodyFixture.compare(
            "let linter = ProjectLinter()\nlet result = linter.analyze(path)\n#expect(result.isEmpty)",
            "let issues = ProjectLinter().analyze(path)\n#expect(issues.isEmpty)"
        ) == Self.structural)
    }

    @Test("Renaming a helper inside a local's initializer, keeping the local's name, is structural")
    func helperRenamedInInitializer() throws {
        #expect(try BodyFixture.compare(
            "let issues = lint(source)\n#expect(issues.isEmpty)",
            "let issues = analyze(source)\n#expect(issues.isEmpty)"
        ) == Self.structural)
    }

    @Test("Renaming an inner local that shadows an outer one is structural")
    func shadowingRename() throws {
        let base = """
        let seen = start()
        #expect(seen.isEmpty)
        for item in items {
            let seen = check(item)
            #expect(seen.isValid)
        }
        """
        let head = base.replacing("let seen = check(item)\n    #expect(seen.isValid)", with: """
        let observed = check(item)
            #expect(observed.isValid)
        """)
        #expect(head != base)
        #expect(try BodyFixture.compare(base, head) == Self.structural)
    }

    @Test("A local named like the helper its initializer calls: renaming it is structural")
    func calleeNamedLikeLocal() throws {
        #expect(try BodyFixture.compare(
            "let function = try #require(function(\"countOf\"))\n#expect(function.isPublic)",
            "let countOf = try #require(function(\"countOf\"))\n#expect(countOf.isPublic)"
        ) == Self.structural)
        let facts = try BodyFixture.facts("let value = value(of: 1)\n#expect(value.isValid)")
        #expect(facts.bindings == [
            LocalBindingFact(id: 0, name: "value", definition: "value ( of : #lit )", inlineForm: "value ( of : 1 )"),
        ])
    }

    @Test("Renaming a local used in an interpolated expected value is structural")
    func interpolatedExpected() throws {
        #expect(try BodyFixture.compare(
            "let name = load()\n#expect(message == \"Hello, \\(name)\")",
            "let person = load()\n#expect(message == \"Hello, \\(person)\")"
        ) == Self.structural)
        let xctest = { (name: String) in
            try BodyFixture.xctest(
                "let \(name) = next()\nXCTAssertEqual(greet(\(name)), \"\\(\(name)) isn't an operator\")"
            )
        }
        let comparison = SwiftBodyComparator().compare(base: try xctest("word"), head: try xctest("token"))
        #expect(comparison == Self.structural)
    }

    @Test("Renaming a local used in an interpolated input literal is structural")
    func interpolatedInput() throws {
        #expect(try BodyFixture.compare(
            "let dir = root()\nlet package = load(\"\\(dir)/Package.swift\")\n#expect(package.count == 1)",
            "let directory = root()\nlet package = load(\"\\(directory)/Package.swift\")\n#expect(package.count == 1)"
        ) == Self.structural)
    }

    @Test("A for-in variable renamed through a destructuring change is structural")
    func forInDestructuring() throws {
        #expect(try BodyFixture.compare(
            "for (key, value) in table {\n#expect(value.isValid)\n}",
            "for (_, entry) in table {\n#expect(entry.isValid)\n}"
        ) == Self.structural)
    }

    @Test("A closure parameter reads as its position, named or anonymous")
    func closureParameter() throws {
        #expect(try BodyFixture.compare(
            "#expect(values.allSatisfy { value in value > 0 })",
            "#expect(values.allSatisfy { $0 > 0 })"
        ) == Self.structural)
    }

    // MARK: Oracle changes

    @Test("N9: asserting on a different variable is assertive/changed")
    func differentReferent() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "let errors = validate()\n#expect(errors.isEmpty)",
                "let warnings = lint()\nlet errors = validate()\n#expect(warnings.isEmpty)"
            ),
            .changed,
            reasons: ["condition changed"]
        )
    }

    @Test("Swapping the operands of a comparison of two locals is changed")
    func swappedOperands() throws {
        let locals = "let a = make(1)\nlet b = make(2)\n"
        BodyFixture.expectAssertive(
            try BodyFixture.compare(locals + "#expect(a < b)", locals + "#expect(b < a)"),
            .changed,
            reasons: ["condition changed"]
        )
    }

    @Test("isEmpty → contains on the same local is changed")
    func isEmptyToContains() throws {
        BodyFixture.expectAssertive(
            try BodyFixture.compare(
                "let issues = lint()\n#expect(issues.isEmpty)",
                "let issues = lint()\n#expect(issues.contains { $0.isError })"
            ),
            .changed,
            reasons: ["condition changed"]
        )
    }

    @Test("A literal inside a paired local's initializer is an input")
    func literalsAreInputs() throws {
        let assertion = "\nlet issues = lint(source)\n#expect(issues.isEmpty)"
        #expect(try BodyFixture.compare(#"let source = "a""# + assertion, #"let source = "b""# + assertion)
            == Self.input)
        let fits = "\nlet box = pack(size)\n#expect(box.fits)"
        #expect(try BodyFixture.compare("let size = g(.small)" + fits, "let size = g(Size.large)" + fits)
            == Self.input)
        // Pairing definitions mask literals, so a renamed local whose literal changed still pairs.
        #expect(try BodyFixture.compare(
            #"let issues = lint("a")"# + "\n#expect(issues.isEmpty)",
            #"let findings = lint("b")"# + "\n#expect(findings.isEmpty)"
        ) == Self.input)
    }

    // MARK: Recorded facts

    @Test("Bindings in declaration order with their definitions; uses as placeholders")
    func recordedBindings() throws {
        let facts = try BodyFixture.facts("""
        let source = "x"
        let (first, second) = try pair(source)
        var total = 0
        total += 1
        var list = make()
        mutate(&list)
        let flag: Bool
        flag = compute()
        for item in items { #expect(item.isValid) }
        #expect(values.allSatisfy { value in value > second })
        #expect(check(total, list, flag))
        """)
        // Revised D12: a mutation after every use of its binding is dropped, so the last
        // assertion uses `total`, `list` and `flag` to keep theirs.
        let first = "pair ( ⟨0⟩ ) #0"
        let second = "pair ( ⟨0⟩ ) #1"
        let loop = "for-in( items )"
        let param = "closure-param( values . allSatisfy )#0"
        let mutation = LocalBindingFact.mutationSeparator
        #expect(facts.bindings == [
            LocalBindingFact(id: 0, name: "source", definition: "#lit", inlineForm: "\" x \"", isLiteral: true),
            LocalBindingFact(id: 1, name: "first", definition: first, kind: .destructured, inlineForm: first),
            LocalBindingFact(id: 2, name: "second", definition: second, kind: .destructured, inlineForm: second),
            LocalBindingFact(
                id: 3,
                name: "total",
                definition: "#lit" + mutation + "⟨self⟩ += #lit",
                isReassigned: true,
                inlineForm: "0" + mutation + "⟨self⟩ += 1",
                mutations: ["⟨self⟩ += 1"],
                valueLiterals: ["0", nil]
            ),
            LocalBindingFact(
                id: 4,
                name: "list",
                definition: "make ( )" + mutation + "mutate ( & ⟨self⟩ )",
                isReassigned: true,
                inlineForm: "make ( )" + mutation + "mutate ( & ⟨self⟩ )",
                mutations: ["mutate ( & ⟨self⟩ )"],
                valueLiterals: [nil, nil]
            ),
            // An uninitialised `let` stands for its single later assignment.
            LocalBindingFact(id: 5, name: "flag", definition: "compute ( )", inlineForm: "compute ( )"),
            LocalBindingFact(id: 6, name: "item", definition: loop, kind: .forIn, inlineForm: loop),
            LocalBindingFact(id: 7, name: "value", definition: param, kind: .closureParameter, inlineForm: param),
        ])
        #expect(facts.assertions.map(\.subject) == [
            "⟨6⟩ . isValid", "values . allSatisfy { $1.0 > ⟨2@1⟩ }", "check ( ⟨3⟩ , ⟨4⟩ , ⟨5⟩ )",
        ])
    }

    @Test("guard and if bindings, if-let shorthand, catch error and a local shadowed in a closure")
    func bindingForms() throws {
        let facts = try BodyFixture.facts("""
        let config = load()
        guard let value = config.value else { return }
        #expect(value.isValid)
        if let config { #expect(config.isReady) }
        do { try run() } catch { #expect(error.isTimeout) }
        #expect(items.allSatisfy { config in config.isEmpty })
        """)
        #expect(facts.bindings.map(\.name) == ["config", "value", "error", "config"])
        #expect(facts.bindings.map(\.definition) == [
            "load ( )", "⟨0⟩ . value", "catch#0", "closure-param( items . allSatisfy )#0",
        ])
        #expect(facts.bindings.map(\.kind) == [.initializer, .initializer, .pattern, .closureParameter])
        #expect(facts.assertions.map(\.subject) == [
            "⟨1⟩ . isValid",
            "⟨0⟩ . isReady",
            "⟨2⟩ . isTimeout",
            "items . allSatisfy { $1.0 . isEmpty }",
        ])
    }

    @Test("A name in its own initializer and a member name are not local uses")
    func notUses() throws {
        let facts = try BodyFixture.facts("""
        let count = 1
        do {
            let count = count + 1
            #expect(count.isMultiple(of: 2))
        }
        #expect(items.count == count)
        """)
        #expect(facts.bindings.map(\.definition) == ["#lit", "count + #lit"])
        #expect(facts.bindings.map(\.inlineForm) == ["1", "count + 1"])
        #expect(facts.assertions.map(\.subject) == ["⟨1⟩ . isMultiple ( of : 2 )", "items . count , ⟨0⟩"])
    }

    @Test("The recorded forms carry no deny-listed wording (FI-9)")
    func denyListed() throws {
        let facts = try BodyFixture.facts("""
        let source = "x"
        let (first, second) = pair(source)
        for item in items { #expect(item.isValid) }
        #expect(lint(source).isEmpty)
        #expect(values.allSatisfy { value in value > second })
        """)
        #expect(facts.assertions.count == 3)
        let texts = facts.assertions.map(\.subject) + facts.bindings.compactMap(\.definition)
            + facts.bindings.compactMap(\.inlineForm)
        for text in texts {
            #expect(DenyList.violations(in: text).isEmpty, "\(text)")
        }
    }
}
