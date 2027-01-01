// swift-tools-version:6.0
// ID-1's conformance fixture: `td-review inventory --package-path docs/conformance/inventory-fixture
// --format json` must equal docs/conformance/inventory-fixture.json (InventoryGoldenTests).
import PackageDescription

let package = Package(
    name: "Ledger",
    targets: [
        .target(name: "Ledger"),
        .testTarget(name: "LedgerTests", dependencies: ["Ledger"], resources: [.copy("Fixtures")]),
    ]
)
