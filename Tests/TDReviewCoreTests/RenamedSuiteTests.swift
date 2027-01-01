import TDReviewCore
import Testing

private typealias Fixture = RenamedSuiteFixture
private typealias Place = RenamedSuiteFixture.Place

/// D9 (#41): a suite whose tests were matched across a rename, a nesting or a move is compared with its old self.
@Suite("Helpers of renamed, nested and moved suites (D9, #41)")
struct RenamedSuiteTests {
    @Test("A weakened helper is a change wherever the suite went; an unchanged one marks nothing", arguments: [
        Place(suite: ["New"]),
        Place(suite: ["New"], file: "Tests/LedgerTests/N.swift"),
        Place(suite: ["Outer", "Old"]),
        Place(suite: ["Outer", "New"]),
        Place(module: "OtherTests", suite: ["Old"], file: "Tests/OtherTests/P.swift"),
    ])
    private func weakenedHelper(new: Place) {
        for access in ["", "private "] {
            for (text, expected) in [(Fixture.strict, ChangeClass.unchanged), (Fixture.loose, .supportAffected)] {
                let found = Fixture.classByTest(
                    [Fixture.test("sum()", Fixture.old)], [Fixture.item(access + Fixture.strict, Fixture.old)],
                    [Fixture.test("sum()", new)], [Fixture.item(access + text, new)]
                )
                let stayed = new.module == Fixture.old.module ? expected : .unchanged
                #expect(found == ["sum()": expected, "a()": stayed], "\(access)\(text)")
            }
        }
    }

    @Test("A suite attribute and a type nested in the suite are compared with the old suite's")
    func attributesAndNestedTypes() {
        let new = Place(suite: ["New"])
        for (attributes, rate, expected) in [
            ("@ Suite", "1", ChangeClass.unchanged), ("@ Suite ( . serialized )", "1", .supportAffected),
            ("@ Suite", "2", .supportAffected),
        ] {
            let found = Fixture.classes(
                [Fixture.test("sum()", Fixture.old)],
                [
                    Fixture.item("@ Suite", Fixture.old, kind: .suiteAttributes),
                    Fixture.item("let rate = 1", Fixture.old, in: ["Rates"]),
                ],
                [Fixture.test("sum()", new)],
                [
                    Fixture.item(attributes, new, kind: .suiteAttributes),
                    Fixture.item("let rate = \(rate)", new, in: ["Rates"]),
                ]
            )
            #expect(found == [expected])
        }
    }

    @Test("The suite's own name in a helper follows the rename, but not as a member or in a string", arguments: [
        ("Old . limit", "New . limit", ChangeClass.unchanged),
        ("Old . limit", "New . other", .supportAffected),
        ("kind . Old", "kind . New", .supportAffected),
        ("\" Old \"", "\" New \"", .supportAffected),
        ("\" see Old . limit \"", "\" see New . limit \"", .supportAffected),
        ("\"\"\" Old \"\"\"", "\"\"\" New \"\"\"", .supportAffected),
        ("f ( \"\"\" a \" Old \"\"\" )", "f ( \"\"\" a \" New \"\"\" )", .supportAffected),
        ("f ( / Old / )", "f ( / New / )", .supportAffected),
        ("f ( / Old / )", "f ( / Old / )", .unchanged),
        ("f ( \" x \" , Old ( ) )", "f ( \" x \" , New ( ) )", .unchanged),
        ("f ( \" x \" , Old . self )", "f ( \" x \" , New . self )", .unchanged),
        ("f ( \" x \" , Old . limit )", "f ( \" x \" , Old . limit )", .supportAffected),
        // Code in an interpolation, and the words around and inside it.
        (#"" a \ ( Old . limit ) b ""#, #"" a \ ( New . limit ) b ""#, .unchanged),
        (#"" a \ ( f ( 1 ) + Old . limit ) ""#, #"" a \ ( f ( 1 ) + New . limit ) ""#, .unchanged),
        (#"" a \ ( f ( 1 ) ) Old ""#, #"" a \ ( f ( 1 ) ) New ""#, .supportAffected),
        (#"" a \ ( f ( " Old " ) ) ""#, #"" a \ ( f ( " New " ) ) ""#, .supportAffected),
        (#"" a ( Old ) ""#, #"" a ( New ) ""#, .supportAffected),
        (#"f ( " a \ ( 1 ) " , Old . self )"#, #"f ( " a \ ( 1 ) " , New . self )"#, .unchanged),
        // Nothing after a raw string is sure to be code.
        ("# \" say \" Old \" #", "# \" say \" New \" #", .supportAffected),
        ("f ( # \" x \" # , Old . self )", "f ( # \" x \" # , New . self )", .supportAffected),
    ])
    private func ownName(before: String, after: String, expected: ChangeClass) {
        let new = Place(suite: ["New"])
        let found = Fixture.classes(
            [Fixture.test("sum()", Fixture.old)], [Fixture.item("let top = \(before)", Fixture.old)],
            [Fixture.test("sum()", new)], [Fixture.item("let top = \(after)", new)]
        )
        #expect(found == [expected])
    }

    @Test("Tests of two suites merged into one: a helper is unchanged only when both suites had it")
    func mergedSuites() {
        let (other, new) = (Place(suite: ["Other"]), Place(suite: ["New"]))
        for (text, expected) in [(Fixture.loose, ChangeClass.unchanged), (Fixture.strict, .supportAffected)] {
            let found = Fixture.classes(
                [Fixture.test("sum()", Fixture.old), Fixture.test("tax()", other)],
                [Fixture.item(Fixture.loose, Fixture.old), Fixture.item(text, other)],
                [Fixture.test("sum()", new), Fixture.test("tax()", new)], [Fixture.item(Fixture.loose, new)]
            )
            #expect(found == [expected])
        }
    }

    @Test("A new suite inside a renamed one is out of reach; a renamed one's nested suite whose test changed is not")
    func nestedSuites() {
        let new = Place(suite: ["New"])
        let added = Fixture.classes(
            [Fixture.test("sum()", Fixture.old)], [],
            [Fixture.test("sum()", new), Fixture.test("fresh()", new, in: ["Extra"])],
            [Fixture.item(Fixture.loose, new, in: ["Extra"])]
        )
        #expect(added == [.unchanged])

        let changed = Fixture.classes(
            [Fixture.test("sum()", Fixture.old), Fixture.test("before()", Fixture.old, in: ["Extra"])],
            [Fixture.item(Fixture.strict, Fixture.old, in: ["Extra"])],
            [Fixture.test("sum()", new), Fixture.test("after()", new, in: ["Extra"])],
            [Fixture.item(Fixture.loose, new, in: ["Extra"])]
        )
        #expect(changed == [.supportAffected])
    }

    @Test("A private helper beside an unchanged item of a renamed suite's extension counts when the file moved too")
    func privateHelperBesideRenamedExtension() {
        let new = Place(suite: ["New"])
        let (oldFile, newFile) = ("Tests/LedgerTests/OldHelpers.swift", "Tests/LedgerTests/NewHelpers.swift")
        for (text, expected) in [(Fixture.strict, ChangeClass.unchanged), (Fixture.loose, .supportAffected)] {
            let found = Fixture.classes(
                [Fixture.test("sum()", Fixture.old)],
                [
                    Fixture.item("func verify ( ) { okay ( 1 ) }", Place(suite: ["Old"], file: oldFile)),
                    Fixture.item("private " + Fixture.strict, Place(suite: ["Old"], file: oldFile)),
                ],
                [Fixture.test("sum()", new)],
                [
                    Fixture.item("func verify ( ) { okay ( 1 ) }", Place(suite: ["New"], file: newFile)),
                    Fixture.item("private " + text, Place(suite: ["New"], file: newFile)),
                ]
            )
            #expect(found == [expected])
        }
    }
}
