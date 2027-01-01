import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

/// ID-3 collisions decided over base ∪ head, and keys that still collide (same key, same file).
@Suite("Key collisions across revisions (ID-2, ID-3, ID-6, D2)")
struct CrossRevisionCollisionTests {
    private static let fileA = "Tests/LedgerTests/A.swift"
    private static let fileB = "Tests/LedgerTests/B.swift"

    /// A snapshot as the profile reports it: collisions resolved within this revision only.
    private static func snapshot(
        _ entries: [InventoryEntry],
        undiscovered: [UndiscoveredFunction] = []
    ) -> InventorySnapshot {
        InventorySnapshot(entries: IdentityResolver.resolveCollisions(entries), undiscovered: undiscovered)
    }

    private static func tieBroken(_ name: String, file: String) -> TestKey {
        TestKey(module: Fixture.module, suitePath: Fixture.suite, name: name, tieBreakerFile: file)
    }

    // MARK: - Tie-breakers over base ∪ head (findings 12, 29)

    @Test("Finding 12a: removing B's same-named test and editing A's keeps A one Modified row")
    func removedTwinEditedSurvivor() throws {
        let base = Self.snapshot([
            Fixture.entry("foo()", file: Self.fileA, body: "a"),
            Fixture.entry("foo()", file: Self.fileB, body: "b"),
        ])
        let head = Self.snapshot([Fixture.entry("foo()", file: Self.fileA, body: "a-edited")])
        let result = Fixture.classify(base: base, head: head)

        #expect(result.rows.count == 2)
        let survivor = try #require(result.rows.first { $0.key == Self.tieBroken("foo()", file: Self.fileA) })
        #expect(survivor.changeClass == .modifiedStructural)
        #expect(survivor.match?.method == .key)
        #expect(survivor.baseKey == survivor.headKey)
        #expect(survivor.flags.contains(.locationDependent))
        let removed = try #require(result.rows.first { $0.key == Self.tieBroken("foo()", file: Self.fileB) })
        #expect(removed.changeClass == .dropped)
        #expect(result.countsByClass == [.modifiedStructural: 1, .dropped: 1])
    }

    @Test("Finding 12b: B's twin losing @Test is Silenced while A's untouched twin stays Unchanged")
    func silencedTwinUntouchedSurvivor() throws {
        let base = Self.snapshot([
            Fixture.entry("foo()", file: Self.fileA, body: "a"),
            Fixture.entry("foo()", file: Self.fileB, body: "b"),
        ])
        let head = Self.snapshot(
            [Fixture.entry("foo()", file: Self.fileA, body: "a")],
            undiscovered: [Fixture.undiscovered("foo()", body: "b-touched")]
        )
        let result = Fixture.classify(base: base, head: head)

        #expect(result.rows.count == 2)
        let survivor = try #require(result.rows.first { $0.key == Self.tieBroken("foo()", file: Self.fileA) })
        #expect(survivor.changeClass == .unchanged)
        #expect(survivor.match?.method == .key)
        let silenced = try #require(result.rows.first { $0.key == Self.tieBroken("foo()", file: Self.fileB) })
        #expect(silenced.changeClass == .silenced)
        #expect(silenced.silenceMarkers == ["no-longer-discoverable"])
    }

    @Test("Finding 29: a same-named test added in another file leaves the old test an Unchanged key match")
    func addedTwinLeavesKeyMatch() throws {
        let base = Self.snapshot([Fixture.entry("parses()", file: Self.fileA, body: "f1")])
        let head = Self.snapshot([
            Fixture.entry("parses()", file: Self.fileA, body: "f1"),
            Fixture.entry("parses()", file: Self.fileB, body: "f2"),
        ])
        let result = Fixture.classify(base: base, head: head)

        #expect(result.rows.count == 2)
        let old = try #require(result.rows.first { $0.key == Self.tieBroken("parses()", file: Self.fileA) })
        #expect(old.changeClass == .unchanged)
        #expect(old.match?.method == .key)
        #expect(old.baseKey == Self.tieBroken("parses()", file: Self.fileA))
        #expect(old.flags.contains(.locationDependent))
        let added = try #require(result.rows.first { $0.key == Self.tieBroken("parses()", file: Self.fileB) })
        #expect(added.changeClass == .new)
        #expect(result.warnings.isEmpty)
    }

    @Test("Finding 29 variant: the loosened assertion of the old test is still reported")
    func addedTwinKeepsLoosening() throws {
        let base = Self.snapshot([Fixture.entry("parses()", file: Self.fileA, body: "eq")])
        let head = Self.snapshot([
            Fixture.entry("parses()", file: Self.fileA, body: "ge"),
            Fixture.entry("parses()", file: Self.fileB, body: "f2"),
        ])
        let comparator = FakeComparator(results: [
            "parses()": BodyComparison(kind: .assertive, direction: .looser, reasons: ["== → >="]),
        ])
        let result = Fixture.classify(base: base, head: head, comparator: comparator)

        let old = try #require(result.rows.first { $0.key == Self.tieBroken("parses()", file: Self.fileA) })
        #expect(old.changeClass == .modifiedAssertive)
        #expect(old.direction == .looser)
        #expect(result.countsByClass == [.modifiedAssertive: 1, .new: 1])
    }

    // MARK: - Keys that still collide: same key, same file (finding 10)

    @Test("Finding 10: deleting one of three overloads in one file drops it; the untouched two stay Unchanged")
    func overloadDeleted() throws {
        let file = Self.fileA
        let base = Self.snapshot([
            Fixture.entry("f(x:)", file: file, line: 1, body: "int", arguments: Fixture.arrayArguments(["1", "2"])),
            Fixture.entry("f(x:)", file: file, line: 5, body: "str", arguments: Fixture.arrayArguments(["\"a\""])),
            Fixture.entry("f(x:)", file: file, line: 9, body: "dbl", arguments: Fixture.arrayArguments(["1.5"])),
        ])
        let head = Self.snapshot([
            Fixture.entry("f(x:)", file: file, line: 1, body: "str", arguments: Fixture.arrayArguments(["\"a\""])),
            Fixture.entry("f(x:)", file: file, line: 5, body: "dbl", arguments: Fixture.arrayArguments(["1.5"])),
        ])
        let result = Fixture.classify(base: base, head: head)

        #expect(result.rows.count == 3)
        #expect(result.countsByClass == [.unchanged: 2, .dropped: 1])
        let dropped = try #require(result.rows.first { $0.changeClass == .dropped })
        #expect(dropped.links.isEmpty)
        #expect(result.rows.allSatisfy { $0.reasons.isEmpty && $0.direction == nil })
        #expect(result.rows.filter { $0.changeClass == .unchanged }.allSatisfy { $0.match?.method == .key })
        #expect(result.warnings == ["key collides after tie-breaking: LedgerTests.LedgerSuite/f(x:) (\(file))"])
    }

    @Test("Finding 10: overloads all edited are never paired; they end Dropped / New linked by possible-split")
    func overloadsAllEditedNeverPaired() {
        let file = Self.fileA
        let base = Self.snapshot([
            Fixture.entry("f(x:)", file: file, line: 1, body: "int"),
            Fixture.entry("f(x:)", file: file, line: 5, body: "str"),
        ])
        let head = Self.snapshot([
            Fixture.entry("f(x:)", file: file, line: 1, body: "int-edited"),
            Fixture.entry("f(x:)", file: file, line: 5, body: "str-edited"),
        ])
        let result = Fixture.classify(base: base, head: head)

        #expect(result.countsByClass == [.new: 2, .dropped: 2])
        #expect(result.rows.allSatisfy { $0.match == nil })
        let groupKey = Self.tieBroken("f(x:)", file: file)
        // One link to the group's key, with the lines of both declarations it can mean (E119).
        let group = RowLink(
            kind: .possibleSplit, target: groupKey,
            targetSpans: [Fixture.entry("f(x:)", line: 1).span, Fixture.entry("f(x:)", line: 5).span]
        )
        #expect(result.rows.allSatisfy { $0.links == [group] })
    }

    @Test("A still-colliding key with exactly one entry per side pairs by key, edited or not")
    func singleEntryPerSidePairsByKey() throws {
        let file = Self.fileA
        let base = InventorySnapshot(entries: [
            Fixture.entry("f(x:)", file: file, line: 1, body: "int"),
            Fixture.entry("f(x:)", file: file, line: 5, body: "str"),
        ])
        let head = InventorySnapshot(entries: [
            Fixture.entry("f(x:)", file: file, line: 1, body: "int-edited"),
            Fixture.entry("g()", file: file, line: 9, body: "str"),
        ])
        let result = Fixture.classify(base: base, head: head)
        // Base collides (two f(x:)), head has one: not one per side, so only an identical
        // body pairs; `str` moves to g() by identical body and `int` is Dropped + New.
        #expect(result.row("g()")?.match?.method == .identicalBody)
        #expect(result.countsByClass == [.unchanged: 1, .dropped: 1, .new: 1])

        let onePerSide = Fixture.classify(
            base: Self.snapshot([Fixture.entry("f(x:)", file: file, body: "int")]),
            head: Self.snapshot([Fixture.entry("f(x:)", file: file, body: "int-edited")])
        )
        let row = try #require(onePerSide.rows.first)
        #expect(onePerSide.rows.count == 1)
        #expect(row.match?.method == .key)
        #expect(row.changeClass == .modifiedStructural)
    }
}
