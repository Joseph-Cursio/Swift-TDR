import TDReviewCore
import TDReviewSwiftProfile
import Testing

/// Manifests for the layout tests.
enum LayoutManifests {
    /// Findings 14 and 24: a test target rooted at `Tests/` itself with excludes, another test
    /// target with a custom path, and a test-support target outside `Tests/`.
    static let custom = """
        // swift-tools-version:6.0
        import PackageDescription

        let settings: [SwiftSetting] = [.swiftLanguageMode(.v6)]

        let package = Package(
            name: "Muter",
            products: [.executable(name: "muter", targets: ["muter"])],
            dependencies: [.package(url: "https://example.invalid/x.git", from: "1.0.0")],
            targets: [
                .executableTarget(name: "muter", dependencies: ["muterCore"]),
                .target(
                    name: "muterCore",
                    dependencies: [.product(name: "X", package: "x")],
                    swiftSettings: settings
                ),
                .target(name: "TestingSupport", dependencies: ["muterCore"], path: "Support/Testing"),
                .testTarget(
                    name: "muterTests",
                    dependencies: ["muterCore", .target(name: "TestingSupport")],
                    path: "Tests/",
                    exclude: ["fixtures", "./Extensions/", "README.md"]
                ),
                .testTarget(
                    name: "AcceptanceTests",
                    dependencies: [.byName(name: "muter")],
                    path: "AcceptanceTests"
                ),
            ]
        )
        """

    /// D19 (revised): an excluded path inside `muterTests` is its resource or snapshot.
    static let muterResource = SwiftPathClassification(pathClass: .resourceOrSnapshot, module: "muterTests")

    /// SW-10 through other test-support targets; `Lib` is in a product, `Unused` has no dependents.
    static let transitive = """
        let package = Package(
            name: "Chain",
            products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [
                .target(name: "Lib"),
                .target(name: "Fixtures", dependencies: ["Lib"]),
                .target(name: "Helpers", dependencies: ["Fixtures", "Lib"]),
                .target(name: "Shared", dependencies: ["Lib"]),
                .executableTarget(name: "tool", dependencies: ["Shared"]),
                .testTarget(name: "ATests", dependencies: ["Helpers", "Lib", "Shared"]),
                .testTarget(name: "BTests", dependencies: ["Fixtures"]),
                .target(name: "Unused"),
            ]
        )
        """

    /// Finding 19: a static manifest whose targets live in `src/`.
    static let srcLayout = """
        let package = Package(
            name: "Src",
            products: [.library(name: "Foo", targets: ["Foo"])],
            targets: [
                .target(name: "Foo"),
                .testTarget(name: "FooTests", dependencies: ["Foo"]),
                .plugin(name: "Gen", capability: .buildTool()),
            ]
        )
        """
}

@Suite("D19: the package layout read from Package.swift without running it")
struct LayoutManifestTests {
    @Test("A static manifest gives targets with kind, root, excludes and SW-10 dependents (findings 14, 24)")
    func staticTargets() throws {
        let layout = SwiftPackageLayout.parse(manifest: LayoutManifests.custom)
        #expect(layout.disclosures == ["targets read from Package.swift without running it (D19)"])
        let targets = try #require(layout.targets)
        #expect(targets == [
            SwiftPackageLayout.Target(
                name: "AcceptanceTests",
                kind: .test,
                root: "AcceptanceTests",
                excluded: [],
                dependentTestModules: []
            ),
            SwiftPackageLayout.Target(
                name: "TestingSupport",
                kind: .testSupport,
                root: "Support/Testing",
                excluded: [],
                dependentTestModules: ["muterTests"]
            ),
            SwiftPackageLayout.Target(
                name: "muter",
                kind: .executable,
                root: "Sources/muter",
                excluded: [],
                dependentTestModules: []
            ),
            SwiftPackageLayout.Target(
                name: "muterCore",
                kind: .regular,
                root: "Sources/muterCore",
                excluded: [],
                dependentTestModules: []
            ),
            SwiftPackageLayout.Target(
                name: "muterTests",
                kind: .test,
                root: "Tests",
                excluded: ["Tests/Extensions", "Tests/README.md", "Tests/fixtures"],
                dependentTestModules: []
            ),
        ])
    }

    @Test("Paths map to their declared target: files directly under a Tests/ root, excludes, custom paths (14, 24)",
          arguments: [
              ("Tests/MuterTestCase.swift", SwiftPathClassification(pathClass: .test, module: "muterTests")),
              ("Tests/Doubles/Spy.swift", SwiftPathClassification(pathClass: .test, module: "muterTests")),
              ("Tests/data.json", SwiftPathClassification(pathClass: .resourceOrSnapshot, module: "muterTests")),
              // D19 (revised): excluded paths inside a test target are its resources or snapshots.
              ("Tests/fixtures/Sample.swift", LayoutManifests.muterResource),
              ("Tests/Extensions/Helper.swift", LayoutManifests.muterResource),
              ("Tests/README.md", LayoutManifests.muterResource),
              ("AcceptanceTests/AccTests.swift", SwiftPathClassification(pathClass: .test, module: "AcceptanceTests")),
              ("Sources/muterCore/Core.swift", SwiftPathClassification(pathClass: .production)),
              ("Sources/muter/main.swift", SwiftPathClassification(pathClass: .production)),
              ("Sources/Unknown/X.swift", SwiftPathClassification(pathClass: .other)),
              ("Package.swift", SwiftPathClassification(pathClass: .manifest)),
              (".swiftlint.yml", SwiftPathClassification(pathClass: .providerConfig)),
              ("README.md", SwiftPathClassification(pathClass: .other)),
          ])
    func manifestPaths(path: String, expected: SwiftPathClassification) {
        let layout = SwiftPackageLayout.parse(manifest: LayoutManifests.custom)
        #expect(layout.classify(path) == expected)
        #expect(layout.testModule(forSwiftFile: path) == (expected.pathClass == .test ? expected.module : nil))
    }

    @Test("SW-10: a test-support path names its target and the test targets depending on it")
    func testSupportPath() {
        let layout = SwiftPackageLayout.parse(manifest: LayoutManifests.custom)
        let classified = layout.classify("Support/Testing/FakeShell.swift")
        #expect(classified == SwiftPathClassification(
            pathClass: .testSupport,
            module: "TestingSupport",
            dependentTestModules: ["muterTests"]
        ))
        #expect(layout.testModule(forSwiftFile: "Support/Testing/FakeShell.swift") == nil)
    }

    @Test("SW-10: test-support reaches through other test-support targets; product and production users disqualify")
    func transitiveTestSupport() throws {
        let layout = SwiftPackageLayout.parse(manifest: LayoutManifests.transitive)
        let targets = try #require(layout.targets)
        let kinds = Dictionary(uniqueKeysWithValues: targets.map { ($0.name, $0.kind) })
        #expect(kinds == [
            "ATests": .test, "BTests": .test, "Fixtures": .testSupport, "Helpers": .testSupport,
            "Lib": .regular, "Shared": .regular, "Unused": .regular, "tool": .executable,
        ])
        let dependents = Dictionary(uniqueKeysWithValues: targets.map { ($0.name, $0.dependentTestModules) })
        #expect(dependents["Fixtures"] == ["ATests", "BTests"])
        #expect(dependents["Helpers"] == ["ATests"])
        #expect(dependents["Lib"]?.isEmpty == true)
        #expect(layout.classify("Sources/Fixtures/F.swift").dependentTestModules == ["ATests", "BTests"])
        #expect(layout.classify("Sources/Shared/S.swift").pathClass == .production)
    }

    @Test("Without a product list or an executable user, SW-10 is not inferred; unreadable products disable it")
    func productsDecideTestSupport() throws {
        // D19 (revised): with no products: and no executable target, Kit is the code under test.
        let noProducts = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", targets: [
                .target(name: "Kit"), .testTarget(name: "KitTests", dependencies: ["Kit"]),
            ])
            """)
        #expect(try #require(noProducts.targets).first { $0.name == "Kit" }?.kind == .regular)
        #expect(noProducts.disclosures.last == SwiftPackageLayout.testSupportNotInferredDisclosure)

        let dynamicProducts = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", products: allProducts, targets: [
                .target(name: "Kit"), .testTarget(name: "KitTests", dependencies: ["Kit"]),
            ])
            """)
        #expect(dynamicProducts.disclosures == [
            SwiftPackageLayout.staticManifestDisclosure,
            SwiftPackageLayout.productsNotStaticDisclosure,
        ])
        #expect(try #require(dynamicProducts.targets).first { $0.name == "Kit" }?.kind == .regular)
    }

    @Test("A target without path: uses the first predefined directory that exists, like SwiftPM (finding 19)")
    func predefinedDirectories() throws {
        let paths = ["src/Foo/F.swift", "Tests/FooTests/FooTests.swift", "Plugins/Gen/main.swift"]
        let layout = SwiftPackageLayout.parse(manifest: LayoutManifests.srcLayout, paths: paths)
        let roots = Dictionary(uniqueKeysWithValues: try #require(layout.targets).map { ($0.name, $0.root) })
        #expect(roots == ["Foo": "src/Foo", "FooTests": "Tests/FooTests", "Gen": "Plugins/Gen"])
        #expect(layout.classify("src/Foo/F.swift").pathClass == .production)
        #expect(layout.classify("Plugins/Gen/main.swift").pathClass == .production)
        #expect(layout.classify("Tests/FooTests/FooTests.swift").module == "FooTests")

        let defaults = SwiftPackageLayout.parse(manifest: LayoutManifests.srcLayout)
        #expect(try #require(defaults.targets).first { $0.name == "Foo" }?.root == "Sources/Foo")
    }

    @Test("A test target at the package root (path: \".\") still leaves the manifest a manifest")
    func rootTarget() {
        let layout = SwiftPackageLayout.parse(manifest: """
            let package = Package(name: "P", targets: [.testTarget(name: "AllTests", path: ".", exclude: ["Docs"])])
            """)
        #expect(layout.classify("Package.swift").pathClass == .manifest)
        #expect(layout.classify("Thing.swift").module == "AllTests")
        // D19 (revised): an excluded path inside a test target is its resource, never a test.
        #expect(layout.classify("Docs/Example.swift").pathClass == .resourceOrSnapshot)
        #expect(layout.testModule(forSwiftFile: "Docs/Example.swift") == nil)
    }

    @Test("D19: with no manifest, the convention and its disclosure")
    func noManifest() {
        let layout = SwiftPackageLayout.parse(manifest: nil)
        #expect(layout.targets == nil)
        #expect(layout.disclosures == ["targets mapped by SwiftPM convention; no Package.swift (D19)"])
        #expect(layout.classify("Tests/LibTests/A.swift").module == "LibTests")
    }

    @Test("D19: anything not static falls back to the convention for the whole package, with a disclosure",
          arguments: [
              #"let package = Package(name: "P", targets: allTargets)"#,
              #"let package = Package(name: "P", targets: [.target(name: name)])"#,
              #"let package = Package(name: "P", targets: [.target(name: "A", path: "Sources/\(dir)")])"#,
              #"let package = Package(name: "P", targets: [.target(name: "A", exclude: excluded)])"#,
              #"let package = Package(name: "P", targets: [.target(name: "A", sources: ["a.swift"])])"#,
              #"let package = Package(name: "P", targets: [.target(name: "A", dependencies: deps)])"#,
              #"let package = Package(name: "P", targets: [.target(name: "A", dependencies: [.when ? "B" : "C"])])"#,
              #"let package = Package(name: "P", targets: [makeTarget("A")])"#,
              #"let package = Package(name: "P", targets: [.target(name: "A")] + extra)"#,
              "let package = Package(name: \"P\", targets: [.target(name: \"A\")])\npackage.targets.append(x)",
              "let package = Package(name: \"P\", targets: [.target(name: \"A\")])\n"
                  + "for t in package.targets { t.path = \"B\" }",
              #"let a = Package(name: "A", targets: []); let b = Package(name: "B", targets: [])"#,
              #"let package = Package(name: "P", targets: [.target(name: "A"""#,
              "// no Package call at all",
          ])
    func notStatic(manifest: String) {
        let layout = SwiftPackageLayout.parse(manifest: manifest)
        #expect(layout.targets == nil)
        #expect(layout.disclosures == [
            "targets mapped by SwiftPM convention; Package.swift is not static, so custom path:/exclude: "
                + "and test-support targets (SW-10) are not honoured (D19)",
        ])
        #expect(layout.classify("Tests/LibTests/A.swift").module == "LibTests")
    }

    @Test("Disclosures carry no deny-listed wording (FI-9)")
    func disclosuresDenyList() {
        let lines = [
            SwiftPackageLayout.staticManifestDisclosure,
            SwiftPackageLayout.conventionFallbackDisclosure,
            SwiftPackageLayout.noManifestDisclosure,
        ]
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }
}
