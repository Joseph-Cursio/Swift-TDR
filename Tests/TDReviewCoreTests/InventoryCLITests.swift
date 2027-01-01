import Foundation
import Testing

/// ID-1 through the built binary: `td-review inventory --format json` on the conformance fixture
/// prints the frozen expected inventory (E80). `InventoryGoldenTests` rewrites the golden.
@Suite("td-review inventory equals the frozen conformance inventory (ID-1)")
struct InventoryCLITests {
    @Test("The binary's JSON equals docs/conformance/inventory-fixture.json byte for byte")
    func matchesGolden() throws {
        let root = PRReportDocumentTests.root
        let run = try CLIRun.tdReview([
            "inventory", "--package-path", root.appending(path: "docs/conformance/inventory-fixture").path,
            "--format", "json",
        ])
        #expect(run.status == 0)
        let goldenPath = root.appending(path: "docs/conformance/inventory-fixture.json")
        let golden = try String(contentsOf: goldenPath, encoding: .utf8)
        #expect(run.stdout == golden, "stale: build; TD_REVIEW_WRITE_GOLDEN=1 swift test --filter InventoryGolden")
    }

    @Test("Tests directly in Tests/ are listed, and how the targets were found goes to standard error (D19, D26)")
    func filesDirectlyInTests() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", """
            // swift-tools-version:5.9
            import PackageDescription
            let package = Package(name: "Kit", targets: [.target(name: "Kit"), .testTarget(name: "KitTests")])
            """)
        try fixture.write("Sources/Kit.swift", "")
        try fixture.write("Tests/FlatTests.swift", "import Testing\n@Test func flat() {}\n")
        let run = try CLIRun.tdReview(["inventory", "--package-path", fixture.root.path])
        #expect(run.status == 0)
        #expect(run.stdout.hasPrefix("1 tests (1 "))
        #expect(run.stdout.contains("KitTests/flat()  Tests/FlatTests.swift:2"))
        let note = "note: targets read from Package.swift without running it (D19)\n"
        #expect(run.stderr == note)

        try fixture.symlink("Tests/gone.swift", to: "absent.swift")
        try fixture.write("Tests/Twice.swift", "import Testing\n@Test func u() {}\n@Test func u() {}\n")
        let json = try CLIRun.tdReview(["inventory", "--package-path", fixture.root.path, "--format", "json"])
        #expect(json.status == 0)
        #expect(try JSONSerialization.jsonObject(with: Data(json.stdout.utf8)) is [Any])
        #expect(json.stderr == note
            + "warning: 1 symbolic link(s) could not be resolved and were skipped (D20): Tests/gone.swift\n"
            + "warning: key still collides after tie-breaking: KitTests/u() (Tests/Twice.swift)\n")
    }

    @Test("A directory that is no package is a usage error (RP-8)")
    func noPackage() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let run = try CLIRun.tdReview(["inventory", "--package-path", fixture.root.path])
        #expect(run.status == 2)
        let reason = "it has no Package.swift and no Tests directory."
        #expect(run.stderr.contains("Could not read the tests of \(fixture.root.path): \(reason)"))
    }
}
