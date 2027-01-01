import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D19 (revised): when SW-10 is inferred, what `exclude:` and `resources:` mean inside a test
/// target, and which `Package@swift-*.swift` file is read.
@Suite("D19: SW-10 inference limits, resources and excludes in test targets, versioned manifests")
struct LayoutProductsAndResourcesTests {
    private static func kind(_ layout: SwiftPackageLayout, _ name: String) throws -> SwiftPackageTarget.Kind? {
        try #require(layout.targets).first { $0.name == name }?.kind
    }

    // MARK: - N1: no products

    @Test("N1: with no products: and no executable target, the code under test stays production, disclosed")
    func noProductsNoInference() throws {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "App", targets: [
                .target(name: "Lib"),
                .testTarget(name: "LibTests", dependencies: ["Lib"]),
            ])
            """)
        #expect(try Self.kind(layout, "Lib") == .regular)
        #expect(layout.classify("Sources/Lib/Lib.swift") == SwiftPathClassification(pathClass: .production))
        #expect(layout.disclosures == [
            SwiftPackageLayout.staticManifestDisclosure,
            SwiftPackageLayout.testSupportNotInferredDisclosure,
        ])
    }

    @Test("N1: an empty products: list is the same as none")
    func emptyProducts() throws {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "App", products: [], targets: [
                .target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"]),
            ])
            """)
        #expect(try Self.kind(layout, "Lib") == .regular)
        #expect(layout.disclosures.contains(SwiftPackageLayout.testSupportNotInferredDisclosure))
    }

    @Test("N1: with no products:, an executable target's dependencies identify the code under test")
    func noProductsWithExecutable() throws {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "Tool", targets: [
                .executableTarget(name: "tool", dependencies: ["Core"]),
                .target(name: "Core"),
                .target(name: "Support", dependencies: ["Core"]),
                .testTarget(name: "CoreTests", dependencies: ["Core", "Support"]),
            ])
            """)
        #expect(try Self.kind(layout, "Core") == .regular)
        #expect(try Self.kind(layout, "Support") == .testSupport)
        #expect(layout.disclosures == [SwiftPackageLayout.staticManifestDisclosure])
    }

    @Test("N1: with nothing SW-10 could infer, there is no extra disclosure")
    func noCandidatesNoDisclosure() {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", targets: [.target(name: "Lib"), .testTarget(name: "LibTests")])
            """)
        #expect(layout.disclosures == [SwiftPackageLayout.staticManifestDisclosure])
    }

    // MARK: - N3: products that are not static

    @Test("N3: products: that are not static disable SW-10 with a disclosure",
          arguments: [
              #"products: [.library(name: "Lib", targets: ["Lib"])] + [],"#,
              #"products: ["Lib"].map { .library(name: $0, targets: [$0]) },"#,
              #"products: [.iOSApplication(name: "App")],"#,
              "products: allProducts,",
          ])
    func productsNotStatic(products: String) throws {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", \(products) targets: [
                .target(name: "Lib"),
                .target(name: "Support", dependencies: ["Lib"]),
                .testTarget(name: "LibTests", dependencies: ["Lib", "Support"]),
            ])
            """)
        #expect(try Self.kind(layout, "Support") == .regular)
        #expect(layout.disclosures == [
            SwiftPackageLayout.staticManifestDisclosure,
            SwiftPackageLayout.productsNotStaticDisclosure,
        ])
    }

    @Test("N3: any .products member access makes the products not static")
    func productsMemberAccess() throws {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
                .target(name: "Lib"),
                .target(name: "Support", dependencies: ["Lib"]),
                .testTarget(name: "LibTests", dependencies: ["Lib", "Support"]),
            ])
            package.products.append(.library(name: "Support", targets: ["Support"]))
            """)
        #expect(try Self.kind(layout, "Support") == .regular)
        #expect(layout.disclosures.contains(SwiftPackageLayout.productsNotStaticDisclosure))
    }

    // MARK: - N4: resources

    @Test("N4: paths under a test target's .copy/.process resources are resource/snapshot, never inventoried")
    func testTargetResources() {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
                .target(name: "Lib", resources: [.process("Assets")]),
                .testTarget(
                    name: "FooTests",
                    dependencies: ["Lib"],
                    resources: [.copy("Fixtures"), .process("data.json"), .process("Strings", localization: .default)]
                ),
            ])
            """)
        let fixture = "Tests/FooTests/Fixtures/SampleProject/SampleProjectTests.swift"
        #expect(layout.classify(fixture) == SwiftPathClassification(pathClass: .resourceOrSnapshot, module: "FooTests"))
        #expect(layout.testModule(forSwiftFile: fixture) == nil)
        #expect(layout.classify("Tests/FooTests/Strings/L.swift").pathClass == .resourceOrSnapshot)
        #expect(layout.classify("Tests/FooTests/FixturesNot/A.swift").pathClass == .test)
        #expect(layout.classify("Tests/FooTests/FooTests.swift").pathClass == .test)
        #expect(layout.classify("Sources/Lib/Assets/x.png").pathClass == .production)
    }

    @Test("N4: a resources: entry in any other form is not static",
          arguments: [#"[.copy(dir)]"#, #"[.embedInCode("a.txt")]"#, "allResources", #"[.copy("a\(x)")]"#])
    func resourcesNotStatic(resources: String) {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", targets: [.testTarget(name: "FooTests", resources: \(resources))])
            """)
        #expect(layout.targets == nil)
    }

    // MARK: - Revised D19: excludes inside a test target

    @Test("D19: an exclude: inside a test target's root is resource/snapshot of it; elsewhere it stays other")
    func excludesInTestTarget() {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
                .target(name: "Lib", exclude: ["Notes"]),
                .testTarget(name: "LibTests", dependencies: ["Lib"], path: "Tests", exclude: ["__Snapshots__", "fx"]),
            ])
            """)
        #expect(layout.classify("Tests/__Snapshots__/A/test_a.1.txt")
            == SwiftPathClassification(pathClass: .resourceOrSnapshot, module: "LibTests"))
        #expect(layout.classify("Tests/fx/Sample/SampleTests.swift")
            == SwiftPathClassification(pathClass: .resourceOrSnapshot, module: "LibTests"))
        #expect(layout.testModule(forSwiftFile: "Tests/fx/Sample/SampleTests.swift") == nil)
        #expect(layout.classify("Sources/Lib/Notes/n.md") == SwiftPathClassification(pathClass: .other))
    }

    // MARK: - E99: files SwiftPM would not build

    @Test("E99: the manifest layout is unchanged; the same files under a fallback read as SwiftPM would build them")
    func fileRulesOnlyUnderConvention() {
        let paths = [
            "Sources/Lib/Lib.swift", "Sources/Lib/shim.c", "Sources/Lib/rates.txt", "Sources/Lib/Notes/n.md",
            "Sources/Lib/CMakeLists.txt",
        ]
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
                .target(name: "Lib", exclude: ["CMakeLists.txt"], resources: [.copy("rates.txt")]),
            ])
            """, paths: paths)
        #expect(layout.targets != nil)
        #expect(layout.classify("Sources/Lib/rates.txt").pathClass == .production)
        #expect(layout.classify("Sources/Lib/Notes/n.md").pathClass == .production)
        #expect(layout.classify("Sources/Lib/CMakeLists.txt").pathClass == .other)
        #expect(layout.classify("Sources/Lib/Lib.swift").pathClass == .production)

        let fallback = SwiftPackageLayout.parse(manifest: """
            let files = ["CMakeLists.txt"]
            let package = Package(name: "P", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
                .target(name: "Lib", exclude: files, resources: [.copy("rates.txt")]),
            ])
            """, paths: paths)
        #expect(fallback.targets == nil)
        #expect(fallback.classify("Sources/Lib/rates.txt").pathClass == .other)
        #expect(fallback.classify("Sources/Lib/Notes/n.md").pathClass == .other)
        #expect(fallback.classify("Sources/Lib/CMakeLists.txt").pathClass == .other)
        #expect(fallback.classify("Sources/Lib/Lib.swift").pathClass == .production)
        #expect(fallback.classify("Sources/Lib/shim.c").pathClass == .production)
    }

    @Test("E99: under the convention, Tests/<Target>/ keeps D10 for a file SwiftPM would not build")
    func testTargetKeepsD10() {
        let fallback = SwiftPackageLayout.parse(manifest: "let x = dynamic()", paths: ["Tests/LibTests/T.swift"])
        #expect(fallback.classify("Tests/LibTests/CMakeLists.txt")
            == SwiftPathClassification(pathClass: .resourceOrSnapshot, module: "LibTests"))
    }

    // MARK: - N5: version-specific manifests

    // Which manifest file is read (N5, E84): ManifestSelectionTests.

    @Test("N5: the disclosure names the manifest file that was read")
    func disclosureNamesFile() {
        let manifest = #"let package = Package(name: "P", targets: [.testTarget(name: "T", path: "Tests/Unit")])"#
        let layout = SwiftPackageLayout.parse(manifest: manifest, manifestName: "Package@swift-6.0.swift")
        #expect(layout.disclosures == ["targets read from Package@swift-6.0.swift without running it (D19)"])
        #expect(layout.classify("Tests/Unit/FooTests.swift").module == "T")
        let fallback = SwiftPackageLayout.parse(manifest: "let x = 1", manifestName: "Package@swift-6.0.swift")
        #expect(fallback.disclosures.first?.contains("Package@swift-6.0.swift is not static") == true)
    }

    @Test("New disclosures carry no deny-listed wording (FI-9)")
    func denyList() {
        let lines = [
            SwiftPackageLayout.testSupportNotInferredDisclosure,
            SwiftPackageLayout.productsNotStaticDisclosure,
            SwiftPackageLayout.staticManifestDisclosure(for: "Package@swift-6.0.swift"),
            SwiftPackageLayout.conventionFallbackDisclosure(for: "Package@swift-6.0.swift"),
        ]
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }
}
