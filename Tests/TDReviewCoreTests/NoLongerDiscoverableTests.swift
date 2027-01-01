import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

@Suite("No longer discoverable is Silenced (D6, CL-5)")
struct NoLongerDiscoverableTests {
    // MARK: - No longer discoverable (D6)

    @Test("XCTest testFoo renamed to an undiscovered foo is Silenced no-longer-discoverable")
    func xctestPrefixRemoved() throws {
        let base = InventorySnapshot(entries: [Fixture.entry("testFoo", framework: "xctest", body: "old")])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered("foo", body: "new")])
        let result = Fixture.classify(base: base, head: head)

        let row = try #require(result.rows.first)
        #expect(result.rows.count == 1)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["no-longer-discoverable"])
        #expect(row.key == Fixture.key("testFoo"))
        #expect(row.baseKey == Fixture.key("testFoo"))
        #expect(row.headKey == nil)
        #expect(row.match == nil)
        #expect(row.framework == "xctest")
    }

    @Test("@Test removed, function kept with the same name, is Silenced")
    func testAttributeRemoved() {
        let base = InventorySnapshot(entries: [Fixture.entry("rounds()", body: "old")])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered("rounds()", body: "edited")])
        let result = Fixture.classify(base: base, head: head)
        #expect(result.row("rounds()")?.changeClass == .silenced)
    }

    @Test(
        "A prefixed name such as DISABLED_testFoo is Silenced",
        arguments: ["DISABLED_testFoo", "xtestFoo", "XTESTFOO"]
    )
    func nameContainsBaseName(candidate: String) {
        let base = InventorySnapshot(entries: [Fixture.entry("testFoo", framework: "xctest")])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered(candidate)])
        #expect(Fixture.classify(base: base, head: head).row("testFoo")?.changeClass == .silenced)
    }

    @Test("A helper whose name only continues a deleted test's name is no trace of it (E130)", arguments: [
        ("testFooData", ChangeClass.dropped), ("testfoodata", .dropped), ("old_testFooData", .silenced),
    ])
    func nameContinuesBaseName(candidate: String, expected: ChangeClass) {
        let base = InventorySnapshot(entries: [Fixture.entry("testFoo", framework: "xctest", body: "old")])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered(candidate, body: "new")])
        #expect(Fixture.classify(base: base, head: head).row("testFoo")?.changeClass == expected)
    }

    @Test("An identical non-empty body with an unrelated name is Silenced")
    func identicalBodyUnrelatedName() {
        let base = InventorySnapshot(entries: [Fixture.entry("testFoo", framework: "xctest", body: "same")])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered("helperBar", body: "same")])
        #expect(Fixture.classify(base: base, head: head).row("testFoo")?.changeClass == .silenced)
    }

    @Test("An identical empty body with an unrelated name is not a candidate")
    func identicalEmptyBodyIsNotCandidate() {
        let base = InventorySnapshot(entries: [
            Fixture.entry("testFoo", framework: "xctest", body: "e", isEmptyBody: true),
        ])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered("helperBar", body: "e", isEmptyBody: true)])
        #expect(Fixture.classify(base: base, head: head).row("testFoo")?.changeClass == .dropped)
    }

    @Test("A candidate in another suite or module is not related")
    func candidateScope() {
        let base = InventorySnapshot(entries: [Fixture.entry("testFoo", framework: "xctest", body: "same")])
        let head = InventorySnapshot(undiscovered: [
            Fixture.undiscovered("foo", suite: ["OtherSuite"], body: "same"),
            Fixture.undiscovered("foo", module: "OtherTests", body: "same"),
        ])
        #expect(Fixture.classify(base: base, head: head).row("testFoo")?.changeClass == .dropped)
    }

    @Test("An unrelated name and body is Dropped")
    func unrelatedCandidate() {
        let base = InventorySnapshot(entries: [Fixture.entry("testFoo", framework: "xctest")])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered("makeLedger")])
        #expect(Fixture.classify(base: base, head: head).row("testFoo")?.changeClass == .dropped)
    }

    @Test("Each undiscovered candidate silences at most one test")
    func candidateUsedOnce() {
        let base = InventorySnapshot(entries: [
            Fixture.entry("testFoo", framework: "xctest"),
            Fixture.entry("testFooBar", framework: "xctest"),
        ])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered("DISABLED_testFooBar")])
        let result = Fixture.classify(base: base, head: head)
        #expect(result.countsByClass == [.silenced: 1, .dropped: 1])
        // Both names are contained; the longer, more specific base name takes the candidate.
        #expect(result.row("testFooBar")?.changeClass == .silenced)
        #expect(result.row("testFoo")?.changeClass == .dropped)
    }

    @Test("The strongest relation wins: the exact name over a contained name")
    func strongestRelationWins() {
        let base = InventorySnapshot(entries: [
            Fixture.entry("testFoo", framework: "xctest"),
            Fixture.entry("testFooBar", framework: "xctest"),
        ])
        let head = InventorySnapshot(undiscovered: [
            Fixture.undiscovered("testFooBar"),
            Fixture.undiscovered("foo"),
        ])
        let result = Fixture.classify(base: base, head: head)
        #expect(result.countsByClass == [.silenced: 2])
    }

    @Test("An exact-name candidate is not taken by another test that only contains it")
    func exactNameNotStolen() {
        let base = InventorySnapshot(entries: [
            Fixture.entry("testFoo", framework: "xctest"),
            Fixture.entry("testFooBar", framework: "xctest"),
        ])
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered("testFooBar")])
        let result = Fixture.classify(base: base, head: head)
        #expect(result.row("testFooBar")?.changeClass == .silenced)
        #expect(result.row("testFoo")?.changeClass == .dropped)
    }

    @Test("A key match is preferred over an undiscovered candidate")
    func keyMatchFirst() {
        let base = InventorySnapshot(entries: [Fixture.entry("rounds()")])
        let head = InventorySnapshot(
            entries: [Fixture.entry("rounds()")],
            undiscovered: [Fixture.undiscovered("rounds()")]
        )
        #expect(Fixture.classify(base: base, head: head).row("rounds()")?.changeClass == .unchanged)
    }

    @Test("D6 order: an identical-body rename is preferred over an undiscovered candidate")
    func identicalBodyBeforeUndiscovered() throws {
        let base = InventorySnapshot(entries: [Fixture.entry("testFoo", framework: "xctest", body: "same")])
        let head = InventorySnapshot(
            entries: [Fixture.entry("testRenamed", framework: "xctest", body: "same")],
            undiscovered: [Fixture.undiscovered("foo")]
        )
        let result = Fixture.classify(base: base, head: head)
        let row = try #require(result.row("testRenamed"))
        #expect(result.rows.count == 1)
        #expect(row.changeClass == .unchanged)
        #expect(row.match?.method == .identicalBody)
        #expect(row.baseKey == Fixture.key("testFoo"))
    }

    @Test("Finding 11: a helper whose name contains the test name does not steal a pure rename")
    func helperDoesNotStealRename() throws {
        let base = InventorySnapshot(
            entries: [Fixture.entry("parsing()", body: "parse-a")],
            undiscovered: [Fixture.undiscovered("resetParsing()", body: "reset")]
        )
        let head = InventorySnapshot(
            entries: [Fixture.entry("parsingWorks()", body: "parse-a")],
            undiscovered: [Fixture.undiscovered("resetParsing()", body: "reset")]
        )
        let result = Fixture.classify(base: base, head: head)
        let row = try #require(result.row("parsingWorks()"))
        #expect(result.rows.count == 1)
        #expect(row.changeClass == .unchanged)
        #expect(row.match?.method == .identicalBody)
        #expect(row.baseKey == Fixture.key("parsing()"))
    }

    @Test("Finding 28: a rename beside an unchanged helper and a deleted test is one Unchanged row plus Dropped")
    func renameBesideOldHelper() throws {
        let base = InventorySnapshot(
            entries: [
                Fixture.entry("roundTrip()", body: "value-41"),
                Fixture.entry("decode()", body: "decode"),
            ],
            undiscovered: [Fixture.undiscovered("makeRoundTrip()", body: "f-1")]
        )
        let head = InventorySnapshot(
            entries: [Fixture.entry("roundTripPreservesValue()", body: "value-41")],
            undiscovered: [Fixture.undiscovered("makeRoundTrip()", body: "f-1")]
        )
        let result = Fixture.classify(base: base, head: head)
        let row = try #require(result.row("roundTripPreservesValue()"))
        #expect(row.changeClass == .unchanged)
        #expect(row.baseKey == Fixture.key("roundTrip()"))
        #expect(result.row("roundTrip()") == nil)
        #expect(result.row("decode()")?.changeClass == .dropped)
        #expect(result.countsByClass == [.unchanged: 1, .dropped: 1])
    }

    @Test("D6: a candidate present unchanged among the base undiscovered functions is not evidence")
    func unchangedBaseCandidateIsNotEvidence() {
        let base = InventorySnapshot(
            entries: [Fixture.entry("load()"), Fixture.entry("other()")],
            undiscovered: [Fixture.undiscovered("reload()", body: "r")]
        )
        let head = InventorySnapshot(
            entries: [Fixture.entry("other()")],
            undiscovered: [Fixture.undiscovered("reload()", body: "r")]
        )
        let result = Fixture.classify(base: base, head: head)
        #expect(result.row("load()")?.changeClass == .dropped)
    }

    @Test("D6: a base candidate whose body changed at head is still evidence")
    func editedBaseCandidateIsEvidence() {
        let base = InventorySnapshot(
            entries: [Fixture.entry("load()")],
            undiscovered: [Fixture.undiscovered("reload()", body: "r")]
        )
        let head = InventorySnapshot(undiscovered: [Fixture.undiscovered("reload()", body: "r-edited")])
        #expect(Fixture.classify(base: base, head: head).row("load()")?.changeClass == .silenced)
    }

    @Test("D6: one unchanged base copy cancels only one head candidate of the same key and body")
    func unchangedCandidatesCancelAsMultiset() {
        let base = InventorySnapshot(
            entries: [Fixture.entry("load()")],
            undiscovered: [Fixture.undiscovered("reload()", body: "r")]
        )
        let head = InventorySnapshot(undiscovered: [
            Fixture.undiscovered("reload()", body: "r"),
            Fixture.undiscovered("reload()", body: "r"),
        ])
        #expect(Fixture.classify(base: base, head: head).row("load()")?.changeClass == .silenced)
    }
}
