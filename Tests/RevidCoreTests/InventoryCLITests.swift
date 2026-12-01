import Foundation
import Testing

/// ID-1 through the built binary: `revid inventory --format json` on the conformance fixture
/// prints the frozen expected inventory (E80). `InventoryGoldenTests` rewrites the golden.
@Suite("revid inventory equals the frozen conformance inventory (ID-1)")
struct InventoryCLITests {
    @Test("The binary's JSON equals docs/conformance/inventory-fixture.json byte for byte")
    func matchesGolden() throws {
        let root = PRReportDocumentTests.root
        let run = try CLIRun.revid([
            "inventory", "--package-path", root.appending(path: "docs/conformance/inventory-fixture").path,
            "--format", "json",
        ])
        #expect(run.status == 0)
        let goldenPath = root.appending(path: "docs/conformance/inventory-fixture.json")
        let golden = try String(contentsOf: goldenPath, encoding: .utf8)
        #expect(run.stdout == golden, "stale: swift build; REVID_WRITE_GOLDEN=1 swift test --filter InventoryGolden")
    }
}
