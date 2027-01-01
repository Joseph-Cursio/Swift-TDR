import TDReviewCore
import Testing

private typealias Fixture = RenamedSuiteFixture
private typealias Place = RenamedSuiteFixture.Place

/// D9 (#41): which items of a renamed, split, merged or moved suite count, and for which target's tests.
@Suite("What the tests of a renamed or moved suite can reach (D9, #41)")
struct RenamedSuiteReachTests {
    @Test("A helper a suite or file loses on its way to another target marks its tests there, not those it left")
    func lostOnTheWay() {
        for (suite, text) in [(["Old"], "func setUp ( ) { check ( ) }"), ([], "private " + Fixture.strict)] {
            let here = Place(suite: suite)
            let there = Place(module: "OtherTests", suite: suite, file: Fixture.elsewhere.file)
            let found = Fixture.classByTest(
                [Fixture.test("sum()", here)], [Fixture.item(text, here)], [Fixture.test("sum()", there)], []
            )
            #expect(found == ["sum()": .supportAffected, "a()": .unchanged])
        }
    }

    @Test("A private helper weakened in a file that moved to another target with its suite marks only that target")
    func weakenedBesideMovedSuite() {
        func items(_ suite: Place, _ text: String) -> [SupportItem] {
            let around = Place(module: suite.module, suite: [], file: suite.file)
            return [Fixture.item("let one = 1", suite), Fixture.item("private " + text, around)]
        }
        let found = Fixture.classByTest(
            [Fixture.test("sum()", Fixture.old)], items(Fixture.old, Fixture.strict),
            [Fixture.test("sum()", Fixture.elsewhere)], items(Fixture.elsewhere, Fixture.loose)
        )
        #expect(found == ["sum()": .supportAffected, "a()": .unchanged])
    }

    @Test("So does one beside a nested suite that went there too, though none of that suite's tests is matched")
    func weakenedBesideUnmatchedNestedSuite() {
        func items(_ suite: Place, _ text: String) -> [SupportItem] {
            let around = Place(module: suite.module, suite: [], file: suite.file)
            return [Fixture.item("static let one = 1", suite, in: ["Extra"]), Fixture.item("private " + text, around)]
        }
        let stays = Place(suite: ["Old"], file: "Tests/LedgerTests/O.swift")
        let new = Place(module: "OtherTests", suite: ["New"], file: Fixture.elsewhere.file)
        let found = Fixture.classByTest(
            [
                Fixture.test("sum()", stays), Fixture.test("tax()", Fixture.old),
                Fixture.test("before()", Fixture.old, in: ["Extra"]),
            ],
            items(Fixture.old, Fixture.strict),
            [Fixture.test("sum()", stays), Fixture.test("tax()", new), Fixture.test("after()", new, in: ["Extra"])],
            items(new, Fixture.loose)
        )
        #expect(found == ["sum()": .unchanged, "tax()": .supportAffected, "a()": .unchanged])
    }

    @Test("A private helper lost with a file whose shared item stayed marks both targets")
    func lostBesideSharedItem() {
        let (here, stays) = (Place(suite: []), Place(suite: [], file: "Tests/LedgerTests/Q.swift"))
        let found = Fixture.classByTest(
            [Fixture.test("sum()", here)],
            [Fixture.item("func shared ( ) { }", here), Fixture.item("private let rate = 1", here)],
            [Fixture.test("sum()", Place(module: "OtherTests", suite: [], file: Fixture.elsewhere.file))],
            [Fixture.item("func shared ( ) { }", stays)]
        )
        #expect(found == ["sum()": .supportAffected, "a()": .supportAffected])
    }

    @Test("A type that holds no tests counts when it is renamed, moved or nested, its text unchanged or not")
    func typeWithoutTests() {
        let fix = Place(suite: ["Fix"])
        // Tests that used the old name can reach another declaration now, and a type around the new place can capture
        // the names its helpers use.
        for new in [
            Place(suite: ["Fixes"]), Place(suite: ["Big", "Fix"]),
            Place(module: "OtherTests", suite: ["Fix"], file: Fixture.elsewhere.file),
        ] {
            let found = Fixture.classByTest(
                [Fixture.test("sum()", fix, in: ["Sums"])], [Fixture.item("static " + Fixture.strict, fix)],
                [Fixture.test("sum()", new, in: ["Sums"])], [Fixture.item("static " + Fixture.strict, new)]
            )
            #expect(found["sum()"] == .supportAffected)
        }
    }

    @Test("A test that gains another suite's looser helper saw a change, though that suite had it all along")
    func everyCounterpart() {
        let (one, two, new) = (Place(suite: ["One"]), Place(suite: ["Two"]), Place(suite: ["New"]))
        let found = Fixture.classes(
            [Fixture.test("sum()", one), Fixture.test("tax()", two)],
            [Fixture.global(Fixture.strict), Fixture.item(Fixture.loose, one)],
            [Fixture.test("sum()", new), Fixture.test("tax()", new)],
            [Fixture.global(Fixture.strict), Fixture.item(Fixture.loose, new)]
        )
        #expect(found == [.supportAffected])
    }

    @Test("A helper that leaves a suite which stays is a change for the tests that stay")
    func helperLeavesKeptSuite() {
        let new = Place(suite: ["New"])
        let found = Fixture.classes(
            [Fixture.test("sum()", Fixture.old), Fixture.test("tax()", Fixture.old)],
            [Fixture.global(Fixture.loose), Fixture.item(Fixture.strict, Fixture.old)],
            [Fixture.test("sum()", Fixture.old), Fixture.test("tax()", new)],
            [Fixture.global(Fixture.loose), Fixture.item(Fixture.strict, new)]
        )
        #expect(found == [.supportAffected])
    }

    @Test("An enclosing suite counts through the matched tests nested in it, whatever depth they went to")
    func enclosingSuite() {
        let free = Place(suite: [])
        let found = Fixture.classes(
            [Fixture.test("sum()", Fixture.old, in: ["In"]), Fixture.test("gone()", Fixture.old)],
            [Fixture.global(Fixture.loose), Fixture.item("static " + Fixture.strict, Fixture.old)],
            [Fixture.test("sum()", free)], [Fixture.global(Fixture.loose)]
        )
        #expect(found == [.supportAffected])
    }

    @Test("A nested suite counts when one of two merged suites had it")
    func nestedInOneOfTwo() {
        let (other, new) = (Place(suite: ["Other"]), Place(suite: ["New"]))
        let found = Fixture.classes(
            [
                Fixture.test("sum()", Fixture.old), Fixture.test("tax()", other),
                Fixture.test("before()", Fixture.old, in: ["Extra"]),
            ],
            [Fixture.item("static let rate = 1", Fixture.old, in: ["Extra"])],
            [Fixture.test("sum()", new), Fixture.test("tax()", new), Fixture.test("after()", new, in: ["Extra"])],
            [Fixture.item("static let rate = 1", new, in: ["Extra"]), Fixture.item(Fixture.loose, new, in: ["Extra"])]
        )
        #expect(found == [.supportAffected])
    }

    @Test("A nested suite that went with a split-off test counts, though the suite around it stays")
    func nestedInSplitSuite() {
        let new = Place(suite: ["New"])
        let rate = "static let rate = 1"
        let found = Fixture.classes(
            [
                Fixture.test("sum()", Fixture.old), Fixture.test("tax()", Fixture.old),
                Fixture.test("before()", Fixture.old, in: ["Extra"]),
            ],
            [
                Fixture.item(rate, Fixture.old, in: ["Extra"]),
                Fixture.item("static " + Fixture.strict, Fixture.old, in: ["Extra"]),
            ],
            [
                Fixture.test("sum()", Fixture.old), Fixture.test("tax()", new),
                Fixture.test("after()", new, in: ["Extra"]),
            ],
            [Fixture.item(rate, new, in: ["Extra"])]
        )
        #expect(found == [.supportAffected])
    }

    @Test("A private helper only one revision has counts beside an item of a renamed suite's extension")
    func privateHelperOnOneSide() {
        let before = Place(suite: ["Old"], file: "Tests/LedgerTests/OldHelpers.swift")
        let after = Place(suite: ["New"], file: "Tests/LedgerTests/NewHelpers.swift")
        let verify = "func verify ( ) { okay ( 1 ) }"
        for atHead in [true, false] {
            let found = Fixture.classes(
                [Fixture.test("sum()", Fixture.old)],
                [Fixture.item(verify, before)] + (atHead ? [] : [Fixture.item("private " + Fixture.strict, before)]),
                [Fixture.test("sum()", Place(suite: ["New"]))],
                [Fixture.item(verify, after)] + (atHead ? [Fixture.item("private " + Fixture.loose, after)] : [])
            )
            #expect(found == [.supportAffected])
        }
    }

    /// A suite's path and what its helper says.
    struct Side {
        var path: [String]
        var text: String
    }

    @Test("A renamed suite around the suites, and names at two depths, follow a plain rename", arguments: [
        (Side(path: ["Out", "In"], text: "Out . limit"), Side(path: ["Outer", "In"], text: "Outer . limit")),
        (Side(path: ["Out", "In"], text: "Out . limit + In . rate"),
         Side(path: ["Outer", "Inner"], text: "Outer . limit + Inner . rate")),
        (Side(path: ["Old"], text: "Old . limit"), Side(path: ["Outer", "New"], text: "New . limit")),
    ])
    func renamedAround(base: Side, head: Side) {
        func items(_ side: Side) -> [SupportItem] {
            let enclosing = base.path.count > 1
                ? [Fixture.item("static let limit = 1", Place(suite: [side.path[0]]))] : []
            return enclosing + [Fixture.item("let top = \(side.text)", Place(suite: side.path))]
        }
        let found = Fixture.classes(
            [Fixture.test("sum()", Place(suite: base.path)), Fixture.test("before()", Place(suite: [base.path[0]]))],
            items(base),
            [Fixture.test("sum()", Place(suite: head.path)), Fixture.test("after()", Place(suite: [head.path[0]]))],
            items(head)
        )
        #expect(found == [.unchanged])
    }

    @Test("One of several private helpers with the same text, weakened during a rename, is a change")
    func countedHelpers() {
        func items(_ suite: String, _ texts: [String]) -> [SupportItem] {
            texts.enumerated().map { index, text in
                Fixture.item("private " + text, Place(suite: [suite], file: "Tests/LedgerTests/P\(index).swift"))
            }
        }
        func tests(_ suite: String) -> [InventoryEntry] {
            (0...2).map { Fixture.test("t\($0)()", Place(suite: [suite], file: "Tests/LedgerTests/P\($0).swift")) }
        }
        let before = items("Old", [Fixture.strict, Fixture.strict, Fixture.loose])
        for (texts, expected) in [
            ([Fixture.strict, Fixture.strict, Fixture.loose], ChangeClass.unchanged),
            ([Fixture.strict, Fixture.loose, Fixture.loose], .supportAffected),
        ] {
            #expect(Fixture.classes(tests("Old"), before, tests("New"), items("New", texts)) == [expected])
        }
    }

    @Test("A private helper in a renamed file counts beside a folded assertion helper both revisions have (E106)")
    func privateHelperBesideFoldedHelper() {
        let (before, after) = ("Tests/LedgerTests/OldHelpers.swift", "Tests/LedgerTests/NewHelpers.swift")
        // gone() leaves the file for another target; sum() still reaches `okay` through the folded helper.
        let elsewhere = Place(module: "OtherTests", suite: [], file: Fixture.elsewhere.file)
        let kept = Place(suite: ["In"], file: "Tests/LedgerTests/In.swift")
        for moves in [false, true] {
            let sides = [before, after].map { file in
                var test = Fixture.test("sum()", Fixture.old)
                let helper = FoldedHelper(name: "Old.verify", file: file, span: test.span, textHash: "verify")
                test.fold = AssertionFold(helpers: [helper], hash: "fold", body: test.body)
                return test
            }
            let found = Fixture.classByTest(
                [sides[0], Fixture.test("gone()", Place(suite: [], file: before))],
                [Fixture.item("private " + Fixture.strict, Place(suite: [], file: before))],
                [sides[1], Fixture.test("gone()", moves ? elsewhere : kept)],
                [Fixture.item("private " + Fixture.loose, Place(suite: [], file: after))]
            )
            #expect(found["sum()"] == .supportAffected)
        }
    }

    @Test("A copy of a folded assertion helper is no new helper for the target it lands in (E106)")
    func copyOfFoldedHelper() {
        let new = Place(module: "OtherTests", suite: ["New"], file: Fixture.elsewhere.file)
        let beside = Place(module: "OtherTests", suite: ["By"], file: "Tests/OtherTests/By.swift")
        let bystander = Fixture.test("by()", beside)
        var folded = Fixture.test("sum()", Fixture.old)
        let helper = FoldedHelper(
            name: "Old.okay", file: folded.file, span: folded.span, textHash: ContentHash.sha256(Fixture.strict)
        )
        folded.fold = AssertionFold(helpers: [helper], hash: "fold", body: folded.body)
        for (text, expected) in [(Fixture.strict, ChangeClass.unchanged), (Fixture.loose, .supportAffected)] {
            let found = Fixture.classByTest(
                [folded, bystander], [], [Fixture.test("sum()", new), bystander], [Fixture.item(text, new)]
            )
            #expect(found["by()"] == expected)
        }
    }
}
