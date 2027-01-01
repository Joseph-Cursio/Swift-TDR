import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E98 (§12.10, VA-9 (d), SW-9): a review found the first-library line missing when the library
/// reaches the tests through a test-support target (SW-10), or under another package identity (a
/// vendored copy, a fork, the legacy `.package(name:url:)` form), and claimed "first" when the base
/// already had property tests through such a copy, which D16 reads as randomised.
@Suite("First property-test library: through test support, under another identity, not after property tests (E98)")
struct PropertyTestLibraryRegressionTests {
    private static let library = ".product(name: \"PropertyBased\", package: \"swift-property-based\")"
    private static let upstream =
        ".package(url: \"https://github.com/x-sheep/swift-property-based.git\", exact: \"2.0.1\")"
    private static let supportPaths = PropertyTestLibraryTests.paths + ["Sources/ShopTestSupport/Gen.swift"]

    /// A manifest with `Shop`, `ShopTestSupport` (used only by `ShopTests`) and the two test targets.
    private static func manifest(
        dependencies: String = "", support: String = "\"Shop\"", tests: String = "\"Shop\", \"ShopTestSupport\""
    ) -> String {
        """
        // swift-tools-version: 6.0
        import PackageDescription

        let package = Package(
            name: "Shop",
            products: [.library(name: "Shop", targets: ["Shop"])],
            dependencies: [\(dependencies)],
            targets: [
                .target(name: "Shop"),
                .target(name: "ShopTestSupport", dependencies: [\(support)]),
                .testTarget(name: "ShopTests", dependencies: [\(tests)]),
                .testTarget(name: "OtherTests", dependencies: ["Shop"]),
            ]
        )
        """
    }

    private static func causeTargets(base: String, head: String, baseTests: [String: String] = [:]) -> [String] {
        PropertyTestLibrary.causeTargets(
            base: PropertyTestLibraryTests.analysisSide(base, paths: supportPaths, tests: baseTests),
            head: PropertyTestLibraryTests.analysisSide(head, paths: supportPaths)
        )
    }

    @Test("A library added to a test-support target is the cause for the test targets behind it")
    func throughSupportTarget() {
        let base = Self.manifest()
        let head = Self.manifest(dependencies: Self.upstream, support: "\"Shop\", \(Self.library)")
        #expect(Self.causeTargets(base: base, head: head) == ["ShopTests"])
        let support = "ShopTests: support-declaration (SW-9)"
        let rows = [PropertyTestLibraryTests.row("ShopTests", r01: .harnessIncompatible(reason: support))]
        #expect(PropertyTestLibrary.disclosure(rows: rows, targets: ["ShopTests"]) != nil)
    }

    @Test("A new test-support target carrying the library is the cause for the test target that gains it")
    func throughNewSupportTarget() {
        let base = """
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
        let head = Self.manifest(dependencies: Self.upstream, support: "\"Shop\", \(Self.library)")
        #expect(Self.causeTargets(base: base, head: head) == ["ShopTests"])
    }

    @Test("A vendored copy, a fork and the legacy name: form are the library by its product or package name")
    func otherIdentities() {
        let base = Self.manifest()
        let heads = [
            (".package(path: \"Vendor/PropertyBased\")", "PropertyBased"),
            (".package(name: \"PropertyBased\", url: \"https://github.com/x-sheep/swift-property-based.git\", "
                + "from: \"2.0.0\")", "PropertyBased"),
            (".package(url: \"https://example.com/fork/pbt.git\", from: \"2.0.0\")", "pbt"),
        ]
        for (dependency, package) in heads {
            let product = ".product(name: \"PropertyBased\", package: \"\(package)\")"
            let head = Self.manifest(dependencies: dependency, tests: "\"Shop\", \"ShopTestSupport\", \(product)")
            #expect(Self.causeTargets(base: base, head: head) == ["ShopTests"], "\(dependency)")
        }
        let aliased = Self.manifest(
            dependencies: ".package(name: \"PBT\", url: \"https://github.com/x-sheep/swift-property-based.git\", "
                + "from: \"2.0.0\")",
            tests: "\"Shop\", \"ShopTestSupport\", .product(name: \"Other\", package: \"PBT\")"
        )
        #expect(Self.causeTargets(base: base, head: aliased) == ["ShopTests"])
    }

    @Test("Not the first library when the base already has a test D16 reads as randomised")
    func basePropertyTests() {
        let base = Self.manifest()
        let head = Self.manifest(dependencies: Self.upstream, tests: "\"Shop\", \"ShopTestSupport\", \(Self.library)")
        #expect(Self.causeTargets(base: base, head: head) == ["ShopTests"])
        let property = """
            import ShopTestSupport
            import Testing

            @Test func totalIsMonotone() async {
                await propertyCheck(input: Gen.int()) { value in
                    #expect(value == value)
                }
            }
            """
        let baseTests = ["Tests/ShopTests/TotalProperties.swift": property]
        #expect(Self.causeTargets(base: base, head: head, baseTests: baseTests).isEmpty)
    }
}
