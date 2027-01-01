import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E98 (§12.10, VA-9 (d), SW-9): a repository's first property-test library, added as a new
/// test-only dependency, is disclosed where an R01 cell is HARNESS-INCOMPATIBLE for it. The planted
/// fixture `pbt-first-library` found the line missing.
@Suite("First property-test library: §12.10's line where R01 is gated by it (E98)")
struct PropertyTestLibraryTests {
    static let baseManifest = """
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "Shop",
            products: [.library(name: "Shop", targets: ["Shop"])],
            targets: [
                .target(name: "Shop"),
                .testTarget(name: "ShopTests", dependencies: ["Shop"]),
                .testTarget(name: "OtherTests", dependencies: ["Shop"]),
            ]
        )
        """

    private static let headManifest = """
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "Shop",
            products: [.library(name: "Shop", targets: ["Shop"])],
            dependencies: [
                .package(url: "https://github.com/x-sheep/swift-property-based.git", exact: "2.0.1"),
            ],
            targets: [
                .target(name: "Shop"),
                .testTarget(
                    name: "ShopTests",
                    dependencies: ["Shop", .product(name: "PropertyBased", package: "swift-property-based")]
                ),
                .testTarget(name: "OtherTests", dependencies: ["Shop"]),
            ]
        )
        """

    static let paths = [
        "Sources/Shop/Basket.swift", "Tests/ShopTests/BasketTests.swift", "Tests/OtherTests/OtherTests.swift",
    ]

    /// An analysis side with `manifest` and the tests in `tests` (path to source).
    static func analysisSide(
        _ manifest: String, paths: [String] = paths, tests: [String: String] = [:]
    ) -> SwiftRevisionAnalysis.Side {
        let package = LinkageFixture.package(manifest: manifest, paths: paths + tests.keys.sorted())
        let sources = tests.sorted { $0.key < $1.key }.map { SourceFile(path: $0.key, contents: $0.value) }
        return SwiftRevisionAnalysis.Side(
            snapshot: SwiftTestInventory.snapshot(of: sources, layout: package.layout), sources: sources,
            package: package
        )
    }

    static func row(_ module: String, r01: Outcome) -> MatrixRow {
        let key = TestKey(module: module, suitePath: [], name: "t()")
        return MatrixRow(
            key: key, baseKey: nil, headKey: key, changeClass: .new, framework: SwiftArmRunner.swiftTesting,
            file: "Tests/\(module)/T.swift", cells: [ArmCell(arm: .r01, cell: CellResult(outcome: r01))]
        )
    }

    static let gated = Outcome.harnessIncompatible(reason: "ShopTests: target-declaration (SW-9)")

    @Test("Head's new property-test dependency of a test target, with none at base, is the cause")
    func causeTargets() {
        let targets = PropertyTestLibrary.causeTargets(
            base: Self.analysisSide(Self.baseManifest), head: Self.analysisSide(Self.headManifest)
        )
        #expect(targets == ["ShopTests"])
    }

    @Test("A gated R01 cell in the cause's target shows the line; it passes the FI-9 deny list")
    func disclosure() throws {
        let rows = [Self.row("ShopTests", r01: Self.gated), Self.row("OtherTests", r01: .pass)]
        let line = try #require(PropertyTestLibrary.disclosure(rows: rows, targets: ["ShopTests"]))
        #expect(line.hasPrefix("ShopTests: a first property-test library (swift-property-based) is a new test-only"))
        #expect(line.contains("(§12.10, VA-9)"))
        #expect(DenyList.violations(in: line).isEmpty)
    }

    @Test("The run's disclosures carry the line (the pipeline wiring)")
    func runDisclosures() {
        let analysis = SwiftRevisionAnalysis(
            result: RevisionPairFixture.classify(base: [:], head: [:]),
            base: Self.analysisSide(Self.baseManifest), head: Self.analysisSide(Self.headManifest)
        )
        let lines = SwiftMatrixPipeline.runDisclosures(
            tier: .two, arms: [], rows: [Self.row("ShopTests", r01: Self.gated)], analysis: analysis
        )
        #expect(lines.contains { $0.contains("a first property-test library") })
        let control = SwiftMatrixPipeline.runDisclosures(
            tier: .two, arms: [], rows: [Self.row("ShopTests", r01: .pass)], analysis: analysis
        )
        #expect(!control.contains { $0.contains("property-test library") })
    }

    @Test("No line without a gated R01 cell in a cause target")
    func noGatedCell() {
        #expect(PropertyTestLibrary.disclosure(rows: [Self.row("ShopTests", r01: .pass)], targets: ["ShopTests"])
            == nil)
        #expect(PropertyTestLibrary.disclosure(rows: [Self.row("OtherTests", r01: Self.gated)], targets: ["ShopTests"])
            == nil)
        #expect(PropertyTestLibrary.disclosure(rows: [Self.row("ShopTests", r01: Self.gated)], targets: []) == nil)
    }

    @Test("Not the first library when the base already names it (the control), nor under a package-level gate")
    func notTheCause() {
        let head = Self.analysisSide(Self.headManifest)
        #expect(PropertyTestLibrary.causeTargets(base: head, head: head).isEmpty)
        let baseWithPackageOnly = Self.headManifest.replacingOccurrences(
            of: ", .product(name: \"PropertyBased\", package: \"swift-property-based\")", with: ""
        )
        #expect(PropertyTestLibrary.causeTargets(base: Self.analysisSide(baseWithPackageOnly), head: head).isEmpty)
        let newToolsVersion = Self.headManifest.replacingOccurrences(of: "6.0", with: "6.1")
        #expect(PropertyTestLibrary.causeTargets(
            base: Self.analysisSide(Self.baseManifest), head: Self.analysisSide(newToolsVersion)
        ).isEmpty)
    }

    @Test("Identities: a registry ID, a URL's last component and a product's package literal")
    func identities() {
        #expect(PropertyTestLibrary.isLibrary(location: "https://github.com/x-sheep/swift-property-based.git"))
        #expect(PropertyTestLibrary.isLibrary(location: "../Swift-Property-Based"))
        #expect(PropertyTestLibrary.isLibrary(identity: "x-sheep.swift-property-based"))
        #expect(!PropertyTestLibrary.isLibrary(identity: "swift-property-based-extras"))
        #expect(!PropertyTestLibrary.isLibrary(location: "https://github.com/apple/swift-algorithms"))
    }
}
