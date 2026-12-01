import Foundation
import RevidCore
import Testing

private typealias Fixture = ClassificationFixture

@Suite("Change classification of matched tests (CL-1, CL-3, D3, D4, D8)")
struct ChangeClassifierTests {
    // MARK: - Unchanged

    @Test("Same key, same body, same support is Unchanged")
    func unchanged() throws {
        let result = Fixture.classifyPair(base: Fixture.entry("rounds()"), head: Fixture.entry("rounds()"))
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .unchanged)
        #expect(row.direction == nil)
        #expect(row.reasons.isEmpty)
        #expect(row.supportCauses.isEmpty)
        #expect(row.caseDelta == nil)
    }

    @Test("A line shift (only the span and file change) stays Unchanged")
    func lineShift() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", file: "Tests/LedgerTests/A.swift", line: 10),
            head: Fixture.entry("rounds()", file: "Tests/LedgerTests/B.swift", line: 42)
        )
        #expect(result.row("rounds()")?.changeClass == .unchanged)
        #expect(result.row("rounds()")?.file == "Tests/LedgerTests/B.swift")
    }

    // MARK: - Modified (CL-3)

    @Test("A structural comparison is Modified-structural with its reasons")
    func structural() throws {
        let comparator = FakeComparator(results: [
            "rounds()": BodyComparison(kind: .structural, direction: nil, reasons: ["renamed local"]),
        ])
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", body: "a"),
            head: Fixture.entry("rounds()", body: "b"),
            comparator: comparator
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .modifiedStructural)
        #expect(row.direction == nil)
        #expect(row.reasons == ["renamed local"])
    }

    @Test(
        "An assertive comparison is Modified-assertive with its direction",
        arguments: [AssertionDirection.stricter, .looser, .changed, .unknown]
    )
    func assertive(direction: AssertionDirection) throws {
        let comparator = FakeComparator(results: [
            "rounds()": BodyComparison(kind: .assertive, direction: direction, reasons: ["#require → #expect"]),
        ])
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", body: "a"),
            head: Fixture.entry("rounds()", body: "b"),
            comparator: comparator
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .modifiedAssertive)
        #expect(row.direction == direction)
        #expect(row.reasons == ["#require → #expect"])
    }

    @Test("An assertive comparison without a direction reads unknown")
    func assertiveDefaultsToUnknown() {
        let comparator = FakeComparator(results: [
            "rounds()": BodyComparison(kind: .assertive, direction: nil, reasons: []),
        ])
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", body: "a"),
            head: Fixture.entry("rounds()", body: "b"),
            comparator: comparator
        )
        #expect(result.row("rounds()")?.direction == .unknown)
    }

    @Test("An input comparison is Modified-input, with no direction")
    func input() throws {
        let comparator = FakeComparator(results: [
            "rounds()": BodyComparison(kind: .input, direction: .looser, reasons: ["literal 2 → 3"]),
        ])
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds()", body: "a"),
            head: Fixture.entry("rounds()", body: "b"),
            comparator: comparator
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .modifiedInput)
        #expect(row.direction == nil)
        #expect(row.reasons == ["literal 2 → 3"])
    }

    @Test("An arguments-only change calls the comparator")
    func argumentsOnlyChange() {
        let comparator = FakeComparator(results: [
            "rounds(value:)": BodyComparison(kind: .input, direction: nil, reasons: ["arguments changed"]),
        ])
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds(value:)", arguments: Fixture.countedArguments("[1, 2]", count: 2)),
            head: Fixture.entry("rounds(value:)", arguments: Fixture.countedArguments("[1, 2, 3]", count: 3)),
            comparator: comparator
        )
        #expect(result.row("rounds(value:)")?.changeClass == .modifiedInput)
        #expect(result.row("rounds(value:)")?.caseDelta == .counted(added: 1, removed: 0))
    }

    @Test("Same body and same arguments text never call the comparator, and give no case delta (D8)")
    func comparatorNotCalledWhenUnchanged() {
        let comparator = FakeComparator(fallback: BodyComparison(kind: .assertive, direction: .looser, reasons: []))
        let arguments = ArgumentsFacts(text: "[1]", caseCount: 1, caseValues: ["1"])
        let result = Fixture.classifyPair(
            base: Fixture.entry("rounds(value:)", arguments: arguments),
            head: Fixture.entry("rounds(value:)", arguments: arguments),
            comparator: comparator
        )
        #expect(result.row("rounds(value:)")?.changeClass == .unchanged)
        #expect(result.row("rounds(value:)")?.caseDelta == nil)
    }

    @Test("A renamed test whose arguments changed is compared too")
    func renamedWithArgumentChange() {
        let result = Fixture.classifyPair(
            base: Fixture.entry("a(x:)", body: "same", arguments: Fixture.arrayArguments(["1"])),
            head: Fixture.entry("b(x:)", body: "same", arguments: Fixture.arrayArguments(["2"]))
        )
        #expect(result.rows.count == 1)
        #expect(result.row("b(x:)")?.changeClass == .modifiedStructural)
        #expect(result.row("b(x:)")?.caseDelta == .counted(added: 1, removed: 1))
    }

    // MARK: - Row assembly and CL-1

    @Test("Flags are the union of both sides; trial budgets come from head")
    func flagsAndBudgets() throws {
        let result = Fixture.classifyPair(
            base: Fixture.entry("p()", flags: [.configDependent], trialBudgets: [100]),
            head: Fixture.entry("p()", flags: [.randomisedInputs], trialBudgets: [200, nil])
        )
        let row = try #require(result.rows.first)
        #expect(row.flags == [.configDependent, .randomisedInputs])
        #expect(row.trialBudgets == [200, nil])
    }

    @Test("Dropped rows take file, framework and budgets from base")
    func droppedRowFields() throws {
        let result = Fixture.classify(
            base: InventorySnapshot(entries: [
                Fixture.entry("old()", file: "Tests/A.swift", framework: "xctest", trialBudgets: [5]),
            ]),
            head: InventorySnapshot()
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .dropped)
        #expect(row.baseKey == row.key)
        #expect(row.headKey == nil)
        #expect(row.file == "Tests/A.swift")
        #expect(row.framework == "xctest")
        #expect(row.trialBudgets == [5])
        #expect(row.match == nil)
    }

    @Test("New rows have a head key only")
    func newRowFields() throws {
        let result = Fixture.classify(
            base: InventorySnapshot(),
            head: InventorySnapshot(entries: [Fixture.entry("fresh()")])
        )
        let row = try #require(result.rows.first)
        #expect(row.changeClass == .new)
        #expect(row.baseKey == nil)
        #expect(row.headKey == row.key)
    }

    @Test("Class counts sum to the row count, one row per identity, sorted by key")
    func countsSumToRows() {
        let base = InventorySnapshot(entries: [
            Fixture.entry("unchanged()"),
            Fixture.entry("edited()", body: "a"),
            Fixture.entry("silenced()"),
            Fixture.entry("dropped()"),
            Fixture.entry("renamedFrom()", body: "moved"),
        ])
        let head = InventorySnapshot(entries: [
            Fixture.entry("unchanged()"),
            Fixture.entry("edited()", body: "b"),
            Fixture.entry("silenced()", markers: ["disabled"]),
            Fixture.entry("new()"),
            Fixture.entry("renamedTo()", body: "moved"),
        ])
        let result = Fixture.classify(base: base, head: head)

        #expect(result.classCounts.map(\.1).reduce(0, +) == result.rows.count)
        #expect(result.rows.count == 6)
        #expect(result.countsByClass == [
            .unchanged: 2, .modifiedStructural: 1, .silenced: 1, .new: 1, .dropped: 1,
        ])
        #expect(result.rows.map(\.key) == result.rows.map(\.key).sorted())
        #expect(Set(result.rows.map(\.key)).count == result.rows.count)
    }

    @Test("Encoding the result twice gives byte-identical JSON")
    func deterministicJSON() throws {
        let base = InventorySnapshot(entries: [
            Fixture.entry("a()", body: "x", flags: [.randomisedInputs, .configDependent, .locationDependent]),
            Fixture.entry("b()", body: "shared"),
            Fixture.entry("c(x:)", arguments: ArgumentsFacts(text: "[1]", caseCount: 1, caseValues: ["1"])),
        ])
        let head = InventorySnapshot(entries: [
            Fixture.entry("a()", body: "y", flags: [.configDependent, .randomisedInputs, .locationDependent]),
            Fixture.entry("d()", body: "shared"),
            Fixture.entry("e()", body: "shared"),
            Fixture.entry("c(x:)", arguments: ArgumentsFacts(text: "[1, 2]", caseCount: 2, caseValues: ["1", "2"])),
        ])
        let paths = [
            Fixture.path("z.txt", .other),
            Fixture.path("Package.swift", .manifest),
            Fixture.path("Tests/LedgerTests/__Snapshots__/a.png", .resourceOrSnapshot, module: "LedgerTests"),
        ]
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        let first = try encoder.encode(Fixture.classify(base: base, head: head, changedPaths: paths))
        let second = try encoder.encode(Fixture.classify(base: base, head: head, changedPaths: paths.reversed()))
        #expect(first == second)
        let text = try #require(String(bytes: first, encoding: .utf8))
        #expect(text.contains("\"class\" : \"modified-structural\""))
        #expect(text.contains("\"possible-split\""))
    }
}
