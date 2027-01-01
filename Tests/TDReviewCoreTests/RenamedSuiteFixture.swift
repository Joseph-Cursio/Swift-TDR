import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

/// Builders for a suite that is renamed, nested or moved between base and head (D9, #41).
enum RenamedSuiteFixture {
    /// A suite's place: its module, its path and its file.
    struct Place {
        var module = "LedgerTests"
        var suite: [String]
        var file = "Tests/LedgerTests/P.swift"
    }

    static let strict = "func okay ( _ n : Int ) -> Bool { n == 10 }"
    static let loose = "func okay ( _ n : Int ) -> Bool { true }"
    static let old = Place(suite: ["Old"])

    static func item(
        _ text: String, _ place: Place, in nested: [String] = [], kind: SupportItem.Kind = .declaration
    ) -> SupportItem {
        Fixture.item(text, module: place.module, file: place.file, kind: kind, suite: place.suite + nested)
    }

    static func test(_ name: String, _ place: Place, in nested: [String] = []) -> InventoryEntry {
        Fixture.entry(name, module: place.module, suite: place.suite + nested, file: place.file, body: name)
    }

    /// The classes of the tests present at both revisions.
    static func classes(
        _ baseTests: [InventoryEntry],
        _ baseItems: [SupportItem],
        _ headTests: [InventoryEntry],
        _ headItems: [SupportItem]
    ) -> Set<ChangeClass> {
        Set(classByTest(baseTests, baseItems, headTests, headItems).values)
    }

    /// The class of each test present at both revisions; `a()` stays in LedgerSuite.
    static func classByTest(
        _ baseTests: [InventoryEntry],
        _ baseItems: [SupportItem],
        _ headTests: [InventoryEntry],
        _ headItems: [SupportItem]
    ) -> [String: ChangeClass] {
        let result = Fixture.classify(
            base: InventorySnapshot(entries: [Fixture.entry("a()")] + baseTests, supportItems: baseItems),
            head: InventorySnapshot(entries: [Fixture.entry("a()")] + headTests, supportItems: headItems)
        )
        let both = result.rows.filter { $0.baseKey != nil && $0.headKey != nil }
        #expect(both.contains { $0.baseKey != $0.headKey })
        return Dictionary(uniqueKeysWithValues: both.map { ($0.key.name, $0.changeClass) })
    }

    /// The suite `Old` in another target.
    static let elsewhere = Place(module: "OtherTests", suite: ["Old"], file: "Tests/OtherTests/P.swift")

    /// An item at LedgerTests' file scope.
    static func global(_ text: String) -> SupportItem {
        item(text, Place(suite: [], file: "Tests/LedgerTests/Helpers.swift"))
    }
}
