import Foundation
import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// ID-1: the static inventory of the conformance fixture equals the frozen expected inventory,
/// byte for byte, as `td-review inventory --format json` prints it (E80). Every ID-1 field is
/// exercised: key, file, span, body hash, context hash and members (SW-14), assertions,
/// silence markers, config flag and parameterisation.
@Suite("Conformance inventory (ID-1, SW-14)")
struct InventoryGoldenTests {
    static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let fixture = root.appending(path: "docs/conformance/inventory-fixture")
    static let goldenPath = root.appending(path: "docs/conformance/inventory-fixture.json")

    /// What `td-review inventory --package-path <fixture> --format json` prints.
    static func document() throws -> Data {
        try InventoryRenderer.json(SwiftTestInventory.entries(inPackageAt: fixture)) + Data("\n".utf8)
    }

    @Test("The fixture's inventory is golden (rewrite: TD_REVIEW_WRITE_GOLDEN=1 swift test --filter InventoryGolden)")
    func golden() throws {
        let data = try Self.document()
        if ProcessInfo.processInfo.environment["TD_REVIEW_WRITE_GOLDEN"] == "1" {
            try data.write(to: Self.goldenPath)
        }
        let committed = try Data(contentsOf: Self.goldenPath)
        #expect(committed == data, "stale: TD_REVIEW_WRITE_GOLDEN=1 swift test --filter InventoryGolden")
    }

    @Test("Each ID-1 field appears on the fixture's entries")
    func fields() throws {
        let entries = try SwiftTestInventory.entries(inPackageAt: Self.fixture)
        let byName = Dictionary(uniqueKeysWithValues: entries.map { ($0.key.name, $0) })
        #expect(entries.count == 7)
        #expect(byName["singleAmount(amount:)"]?.isParameterized == true)
        #expect(byName["roundsHalfAway()"]?.silenceMarkers == ["disabled"])
        #expect(byName["testSkipped"]?.silenceMarkers == ["xctskip"])
        #expect(byName["macOnly()"]?.flags.contains(.configDependent) == true)
        #expect(byName["totalsEntries()"]?.body.assertions.isEmpty == false)
        #expect(byName["readsFixture()"]?.contextMembers.contains("resource:ledger.json") == true)
        // `makeLedger`'s local `ledger` reaches every declaration named `ledger` (the stored
        // property, the tag): the call graph goes by name, with no index, so it over-reaches (E78).
        #expect(byName["testTotal"]?.contextMembers == [
            "attributes:LedgerCase", "decl:LedgerCase.ledger", "decl:LedgerCase.setUp", "decl:Tag.ledger",
            "decl:makeLedger", "decl:normalised",
        ])
        #expect(entries.allSatisfy { $0.contextHash.count == 64 })
    }
}
