import RevidCore
import Testing

private typealias Fixture = ClassificationFixture

@Suite("Identity matching before classification (ID-5, ID-6, D1, D2, D6)")
struct TestMatcherTests {
    // MARK: - Key match (D1)

    @Test("Same key pairs with method key, score 1.0, threshold 1.0")
    func keyMatch() throws {
        let result = Fixture.classifyPair(base: Fixture.entry("rounds()"), head: Fixture.entry("rounds()"))
        let row = try #require(result.rows.first)
        #expect(result.rows.count == 1)
        #expect(row.match == TestMatch(method: .key, score: 1.0, threshold: 1.0))
        #expect(row.baseKey == row.headKey)
        #expect(row.key == Fixture.key("rounds()"))
    }

    // MARK: - Identical-body rename and move (ID-5, D2)

    @Test("A rename with an identical body is one row matched by identical body, counted once")
    func renameIdenticalBody() throws {
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", body: "same"),
            head: Fixture.entry("roundsHalfUp()", body: "same")
        )
        let row = try #require(result.rows.first)
        #expect(result.rows.count == 1)
        #expect(row.changeClass == .unchanged)
        #expect(row.match == TestMatch(method: .identicalBody, score: 1.0, threshold: 1.0))
        #expect(row.key == Fixture.key("roundsHalfUp()"))
        #expect(row.baseKey == Fixture.key("rounds()"))
        #expect(row.headKey == Fixture.key("roundsHalfUp()"))
        #expect(result.classCounts.map(\.1).reduce(0, +) == 1)
    }

    @Test("Renamed and edited is Dropped plus New, with no links")
    func renamedAndEdited() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", body: "old"),
            head: Fixture.entry("roundsHalfUp()", body: "new")
        )
        #expect(result.rows.count == 2)
        #expect(result.row("rounds()")?.changeClass == .dropped)
        #expect(result.row("roundsHalfUp()")?.changeClass == .new)
        #expect(result.rows.allSatisfy { $0.links.isEmpty && $0.match == nil })
    }

    @Test("A move across modules with an identical body matches")
    func crossModuleMove() throws {
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", module: "LedgerTests", body: "same"),
            head: Fixture.entry("rounds()", module: "MoneyTests", body: "same")
        )
        let row = try #require(result.rows.first)
        #expect(result.rows.count == 1)
        #expect(row.match?.method == .identicalBody)
        #expect(row.key.module == "MoneyTests")
        #expect(row.baseKey?.module == "LedgerTests")
        #expect(row.file == "Tests/MoneyTests/LedgerSuite.swift")
    }

    @Test("Different frameworks never match by body")
    func frameworkMismatch() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("testRounds", framework: "xctest", body: "same"),
            head: Fixture.entry("rounds()", framework: "swift-testing", body: "same")
        )
        #expect(result.row("testRounds")?.changeClass == .dropped)
        #expect(result.row("rounds()")?.changeClass == .new)
    }

    @Test("Empty bodies never match by hash")
    func emptyBodiesNeverMatch() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("placeholderA()", body: "empty", isEmptyBody: true),
            head: Fixture.entry("placeholderB()", body: "empty", isEmptyBody: true)
        )
        #expect(result.rows.map(\.changeClass) == [.dropped, .new])
        let links = result.rows.flatMap(\.links)
        #expect(links.isEmpty)
    }

    @Test("Ambiguous identical bodies are Dropped + New with possible-split links, never merged")
    func ambiguousBodiesSplit() throws {
        let base = InventorySnapshot(entries: [Fixture.entry("total()", body: "shared")])
        let head = InventorySnapshot(entries: [
            Fixture.entry("totalA()", body: "shared"),
            Fixture.entry("totalB()", body: "shared"),
        ])
        let result = Fixture.classify(base: base, head: head)

        #expect(result.rows.count == 3)
        #expect(result.rows.allSatisfy { $0.match == nil })
        let dropped = try #require(result.row("total()"))
        #expect(dropped.changeClass == .dropped)
        #expect(dropped.links == [
            RowLink(kind: .possibleSplit, target: Fixture.key("totalA()")),
            RowLink(kind: .possibleSplit, target: Fixture.key("totalB()")),
        ])
        for name in ["totalA()", "totalB()"] {
            let row = try #require(result.row(name))
            #expect(row.changeClass == .new)
            #expect(row.links == [RowLink(kind: .possibleSplit, target: Fixture.key("total()"))])
        }
    }

    @Test("Ambiguity on the base side links every base test to the head test")
    func ambiguousBaseSide() throws {
        let base = InventorySnapshot(entries: [
            Fixture.entry("a()", body: "shared"),
            Fixture.entry("b()", body: "shared"),
        ])
        let head = InventorySnapshot(entries: [Fixture.entry("merged()", body: "shared")])
        let result = Fixture.classify(base: base, head: head)

        let merged = try #require(result.row("merged()"))
        #expect(merged.changeClass == .new)
        #expect(merged.links.map(\.target) == [Fixture.key("a()"), Fixture.key("b()")])
        #expect(result.row("a()")?.links.map(\.target) == [Fixture.key("merged()")])
        #expect(result.countsByClass == [.new: 1, .dropped: 2])
    }

    @Test("A shared hash on one side only gives no links")
    func sharedHashOneSideOnly() {
        let base = InventorySnapshot(entries: [
            Fixture.entry("a()", body: "shared"),
            Fixture.entry("b()", body: "shared"),
        ])
        let result = Fixture.classify(base: base, head: InventorySnapshot())
        #expect(result.rows.map(\.changeClass) == [.dropped, .dropped])
        let links = result.rows.flatMap(\.links)
        #expect(links.isEmpty)
    }

    @Test("Key-matched tests take no part in body matching")
    func keyMatchedTestsAreNotBodyCandidates() {
        let base = InventorySnapshot(entries: [
            Fixture.entry("kept()", body: "shared"),
            Fixture.entry("old()", body: "shared"),
        ])
        let head = InventorySnapshot(entries: [
            Fixture.entry("kept()", body: "shared"),
            Fixture.entry("renamed()", body: "shared"),
        ])
        let result = Fixture.classify(base: base, head: head)
        #expect(result.rows.count == 2)
        #expect(result.row("kept()")?.match?.method == .key)
        #expect(result.row("renamed()")?.match?.method == .identicalBody)
        #expect(result.row("renamed()")?.baseKey == Fixture.key("old()"))
    }

    // MARK: - CL-1 and determinism

    @Test("Input order does not change the result")
    func inputOrderIndependent() {
        let entries = [
            Fixture.entry("a()", body: "x"),
            Fixture.entry("b()", body: "x"),
            Fixture.entry("c()", body: "y"),
        ]
        let headEntries = [
            Fixture.entry("d()", body: "x"),
            Fixture.entry("e()", body: "y"),
            Fixture.entry("c()", body: "z"),
        ]
        let forward = Fixture.classify(
            base: InventorySnapshot(entries: entries),
            head: InventorySnapshot(entries: headEntries)
        )
        let reversed = Fixture.classify(
            base: InventorySnapshot(entries: entries.reversed()),
            head: InventorySnapshot(entries: headEntries.reversed())
        )
        #expect(forward == reversed)
    }

    @Test("Keys that still collide pair only on an identical body and are warned about, never merged")
    func unresolvedCollisions() {
        let base = InventorySnapshot(entries: [
            Fixture.entry("check(_:)", line: 1, body: "one"),
            Fixture.entry("check(_:)", line: 20, body: "two"),
        ])
        let head = InventorySnapshot(entries: [Fixture.entry("check(_:)", line: 1, body: "one")])
        let result = Fixture.classify(base: base, head: head)
        #expect(result.rows.count == 2)
        #expect(result.countsByClass == [.unchanged: 1, .dropped: 1])
        #expect(result.warnings == [
            "key collides after tie-breaking: LedgerTests.LedgerSuite/check(_:) (Tests/LedgerTests/LedgerSuite.swift)",
        ])
    }
}
