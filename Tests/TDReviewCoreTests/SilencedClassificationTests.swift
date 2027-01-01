import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

@Suite("Silence markers and case deltas on matched tests (D3, D4, D8)")
struct SilencedClassificationTests {
    // MARK: - Silenced (D3, D4)

    @Test("A newly added .disabled marker is Silenced with that marker")
    func newlyDisabled() throws {
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()"),
            head: Fixture.entry("rounds()", markers: ["disabled"])
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .silenced)
        #expect(row.silenceMarkers == ["disabled"])
        #expect(row.match?.method == .key)
        #expect(row.headKey != nil)
    }

    @Test("A marker present on both sides is not Silenced")
    func markerOnBothSides() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", markers: ["disabled"]),
            head: Fixture.entry("rounds()", markers: ["disabled"])
        )
        #expect(result.row("rounds()")?.changeClass == .unchanged)
        #expect(result.row("rounds()")?.silenceMarkers.isEmpty == true)
    }

    @Test("A removed marker is not Silenced")
    func markerRemoved() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", markers: ["disabled"]),
            head: Fixture.entry("rounds()")
        )
        #expect(result.row("rounds()")?.changeClass == .unchanged)
    }

    @Test("Markers count as a multiset: a second copy of a marker is newly added")
    func markerMultiset() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", markers: ["with-known-issue"]),
            head: Fixture.entry("rounds()", markers: ["with-known-issue", "with-known-issue", "enabled-if"])
        )
        #expect(result.row("rounds()")?.changeClass == .silenced)
        #expect(result.row("rounds()")?.silenceMarkers == ["enabled-if", "with-known-issue"])
    }

    @Test("A new test born with a marker is New")
    func bornSilenced() {
        let result = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(entries: [Fixture.entry("rounds()", markers: ["disabled"])])
        )
        #expect(result.row("rounds()")?.changeClass == .new)
        #expect(result.row("rounds()")?.silenceMarkers.isEmpty == true)
    }

    @Test("Silenced wins over a body change and still records support causes")
    func silencedWinsOverBodyChange() throws {
        let comparator = FakeComparator(fallback: BodyComparison(kind: .assertive, direction: .looser, reasons: ["x"]))
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", body: "a", traits: [".tags(.a)"]),
            head: Fixture.entry("rounds()", body: "b", traits: [".tags(.b)"], markers: ["with-known-issue"]),
            comparator: comparator
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .silenced)
        #expect(row.direction == nil)
        #expect(row.reasons.isEmpty)
        #expect(row.supportCauses == [SupportCause(kind: .trait, path: row.file)])
    }

    @Test("A renamed test that gains a marker is Silenced")
    func renamedAndSilenced() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("a()", body: "same"),
            head: Fixture.entry("b()", body: "same", markers: ["disabled"])
        )
        #expect(result.rows.count == 1)
        #expect(result.row("b()")?.changeClass == .silenced)
        #expect(result.row("b()")?.match?.method == .identicalBody)
    }

    // MARK: - Case delta (ID-4, D8)

    @Test("Element lists on both sides give added and removed by multiset difference")
    func caseDeltaFromValues() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("r(x:)", arguments: Fixture.arrayArguments(["1", "2", "2"])),
            head: Fixture.entry("r(x:)", arguments: Fixture.arrayArguments(["2", "3", "4"]))
        )
        #expect(result.row("r(x:)")?.caseDelta == .counted(added: 2, removed: 2))
    }

    @Test("E138: counts on both sides without the cases are not static: their difference would hide exchanged cases")
    func caseDeltaFromCounts() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("r(x:y:)", arguments: ArgumentsFacts(text: "a", caseCount: 6, caseValues: nil)),
            head: Fixture.entry("r(x:y:)", arguments: ArgumentsFacts(text: "b", caseCount: 4, caseValues: nil))
        )
        #expect(result.row("r(x:y:)")?.caseDelta == .notStatic)
    }

    @Test("A side without a static count gives not static")
    func caseDeltaNotStatic() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("r(x:)", arguments: ArgumentsFacts(text: "[1]", caseCount: 1, caseValues: ["1"])),
            head: Fixture.entry("r(x:)", arguments: ArgumentsFacts(text: "Self.cases", caseCount: nil, caseValues: nil))
        )
        #expect(result.row("r(x:)")?.caseDelta == .notStatic)
    }

    @Test("Finding 13: becoming parameterised over an array literal counts the plain side as one case")
    func caseDeltaBecomingParameterised() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("t()", body: "B"),
            head: Fixture.entry("t()", body: "B", arguments: Fixture.arrayArguments(["1", "2", "3"]))
        )
        #expect(result.row("t()")?.caseDelta == .counted(added: 2, removed: 0))
        #expect(result.row("t()")?.caseDelta?.annotation == "2 cases added (static)")
    }

    @Test("Finding 13: no longer parameterised counts the plain side as one case")
    func caseDeltaNoLongerParameterised() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("t()", body: "B", arguments: Fixture.arrayArguments(["1", "2", "3"])),
            head: Fixture.entry("t()", body: "B")
        )
        #expect(result.row("t()")?.caseDelta == .counted(added: 0, removed: 2))
    }

    @Test("Becoming parameterised over a non-literal collection gives not static")
    func caseDeltaOneSideNotStatic() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("r()"),
            head: Fixture.entry("r()", arguments: Fixture.countedArguments("Self.cases", count: nil))
        )
        #expect(result.row("r()")?.caseDelta == .notStatic)
    }
}
