import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D25: a manifest that is not static (D19) keeps the roots of the target calls it spells with
/// literals: a nested `path:` test target owns its directory, and a directory under `Tests/` that no
/// target can hold is no test target. Shaped like Grafluent at 530f277 (#18's probe): the outer test
/// target excludes `Performance` through a function call, and `Tests/Catalogs` is built by no target.
@Suite("D25: literal target roots under the convention fallback")
struct LayoutLiteralTargetsTests {
    /// Not static: `exclude:` calls a function, a test target's dependency names a variable, and the
    /// targets array is filtered on the environment.
    static func manifest(extraTargets: String = "", trailer: String = "") -> String {
        """
        // swift-tools-version: 6.0
        import PackageDescription

        let bazelFiles = ["BUILD.bazel"]
        let support = "KitTestSupport"
        let wasiTests = Context.environment["KIT_WASI_TESTS"].map { Set($0.split(separator: ",").map(String.init)) }

        func testExcludes(_ excludes: [String]) -> [String] {
            wasiTests == nil ? excludes : excludes + ["ExitTests.swift"]
        }

        let targets: [Target] = [
            .target(name: "Flows", exclude: bazelFiles),
            .target(name: "KitTestSupport", dependencies: ["Flows"], path: "Tests/KitTestSupport", exclude: bazelFiles),
            .testTarget(
                name: "FlowsTests",
                dependencies: ["Flows", .target(name: support)],
                exclude: testExcludes(["BUILD.bazel", "Performance"])
            ),
            .testTarget(
                name: "FlowsPerformanceTests",
                dependencies: ["Flows", .target(name: support)],
                path: "Tests/FlowsTests/Performance"
            ),\(extraTargets)
        ]

        let package = Package(
            name: "Kit",
            products: [.library(name: "Flows", targets: ["Flows"])],
            targets: targets.filter { $0.type != .test || wasiTests?.contains($0.name) ?? true }
        )
        \(trailer)
        """
    }

    static let paths = [
        "Package.swift",
        "Sources/Flows/Flows.swift",
        "Tests/Catalogs/Flows/extra_traps.swift",
        "Tests/Catalogs/README.md",
        "Tests/FlowsTests/BUILD.bazel",
        "Tests/FlowsTests/FlowsTests.swift",
        "Tests/FlowsTests/Performance/FlowsPerformanceTests.swift",
        "Tests/FlowsTests/Performance/graph.json",
        "Tests/KitTestSupport/Graphs.swift",
        "Tests/README.md",
    ]

    static let fallbackLine = "targets mapped by SwiftPM convention; Package.swift is not static, so custom "
        + "path:/exclude: and test-support targets (SW-10) are not honoured (D19)"

    static let keptLine = "except: test targets whose path: is a string literal in Package.swift keep it: "
        + "FlowsPerformanceTests (D25)"

    private static func reads(_ pathClass: PathClass, _ module: String? = nil) -> SwiftPathClassification {
        SwiftPathClassification(pathClass: pathClass, module: module)
    }

    private static func layout(_ manifest: String = manifest(), paths: [String] = paths) -> SwiftPackageLayout {
        SwiftPackageLayout.parse(manifest: manifest, paths: paths)
    }

    @Test("D25: a nested literal path: is its own module, and Tests/Catalogs, which no target holds, reads other")
    func refinedClasses() {
        let layout = Self.layout()
        #expect(layout.targets == nil)
        #expect(layout.classify("Tests/FlowsTests/Performance/FlowsPerformanceTests.swift")
            == Self.reads(.test, "FlowsPerformanceTests"))
        #expect(layout.classify("Tests/FlowsTests/Performance/graph.json")
            == Self.reads(.resourceOrSnapshot, "FlowsPerformanceTests"))
        #expect(layout.classify("Tests/FlowsTests/FlowsTests.swift") == Self.reads(.test, "FlowsTests"))
        #expect(layout.classify("Tests/FlowsTests/BUILD.bazel")
            == Self.reads(.resourceOrSnapshot, "FlowsTests"))
        #expect(layout.classify("Tests/Catalogs/Flows/extra_traps.swift") == Self.reads(.other))
        #expect(layout.classify("Tests/Catalogs/README.md") == Self.reads(.other))
        // A literal non-test root under Tests/ keeps its convention reading (SW-10 stays unread).
        #expect(layout.classify("Tests/KitTestSupport/Graphs.swift") == Self.reads(.test, "KitTestSupport"))
        #expect(layout.classify("Sources/Flows/Flows.swift") == Self.reads(.production))
        #expect(layout.classify("Tests/README.md") == Self.reads(.other))
        #expect(layout.testModules == ["FlowsPerformanceTests", "FlowsTests", "KitTestSupport"])
    }

    @Test("D25: the header names the kept literal paths and the directories read other")
    func disclosures() {
        let lines = Self.layout().disclosures
        #expect(lines == [
            Self.fallbackLine,
            Self.keptLine,
            "files under Tests/ that no target in Package.swift can hold read other: Tests/Catalogs (D25)",
        ])
        #expect(lines.allSatisfy { DenyList.violations(in: $0).isEmpty })
        let names = ["A", "B", "C", "D", "E"]
        let many = SwiftPackageLayout.literalTestRootsDisclosure(names, manifestName: "Package.swift")
        #expect(many.hasSuffix("keep it: A, B, C and 2 more (D25)"))
    }

    @Test("D25: the inventory keys a nested target's tests by its own module, as the event stream names them")
    func inventoryModules() {
        let test = "import Testing\n@Test func flows() {}\n"
        let files = [
            SourceFile(path: "Tests/FlowsTests/FlowsTests.swift", contents: test),
            SourceFile(path: "Tests/FlowsTests/Performance/FlowsPerformanceTests.swift", contents: test),
            SourceFile(path: "Tests/Catalogs/Flows/extra_traps.swift", contents: test),
        ]
        let snapshot = SwiftTestInventory.snapshot(of: files, layout: Self.layout())
        #expect(snapshot.entries.map(\.key.module).sorted() == ["FlowsPerformanceTests", "FlowsTests"])
    }

    @Test("D25: the overlay, gates and repair rounds see the same test targets at their read roots")
    func packageTargets() {
        let manifest = Self.manifest()
        let side = SwiftPackageSide(
            layout: Self.layout(), manifest: manifest, manifestName: "Package.swift", paths: Self.paths
        )
        let targets = PackageTargets(side)
        #expect(targets.tests.mapValues(\.root) == [
            "FlowsPerformanceTests": "Tests/FlowsTests/Performance",
            "FlowsTests": "Tests/FlowsTests",
            "KitTestSupport": "Tests/KitTestSupport",
        ])
        #expect(targets.target(holding: "Tests/FlowsTests/Performance/graph.json")?.name == "FlowsPerformanceTests")
    }

    @Test("D25: a test directory an unchanged manifest cannot declare is no target at either revision (E86)")
    func undeclaredTestDirectory() {
        let manifest = Self.manifest()
        func side(_ paths: [String]) -> SwiftPackageSide {
            SwiftPackageSide(
                layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths),
                manifest: manifest, manifestName: "Package.swift", paths: paths
            )
        }
        let head = side(Self.paths + ["Tests/NewTests/NewTests.swift"])
        #expect(head.layout.classify("Tests/NewTests/NewTests.swift").pathClass == .other)
        let drift = ManifestDrift(base: side(Self.paths), head: head)
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated.isEmpty)
    }

    @Test("D25: a target call not read with literals keeps every other Tests/ directory a convention target",
          arguments: [
              "\n    .testTarget(name: \"Gen\" + \"Tests\"),",
              "\n    .testTarget(name: \"GenTests\", path: generatedRoot),",
              "\n    .testTarget(name: \"GenTests\", path: \"Tests/\\(support)\"),",
          ])
    func incomplete(extraTargets: String) {
        let layout = Self.layout(Self.manifest(extraTargets: extraTargets))
        #expect(layout.classify("Tests/FlowsTests/Performance/FlowsPerformanceTests.swift")
            == Self.reads(.test, "FlowsPerformanceTests"))
        #expect(layout.classify("Tests/Catalogs/Flows/extra_traps.swift") == Self.reads(.test, "Catalogs"))
        #expect(layout.disclosures == [
            Self.fallbackLine,
            Self.keptLine,
        ])
    }

    /// Two literal test targets, one inside the other, `extra` after them.
    private static func excluding(_ extra: String = "", trailer: String = "") -> SwiftPackageLayout {
        layout("""
            // swift-tools-version: 6.0
            import PackageDescription
            var targets: [Target] = [
                .testTarget(
                    name: "FlowsTests", exclude: ["BUILD.bazel", "Performance", "Old"], resources: [.copy("Cases")]
                ),
                .testTarget(name: "FlowsPerformanceTests", path: "Tests/FlowsTests/Performance"),
                \(extra)
            ]
            \(trailer)
            let package = Package(name: "Kit", targets: targets)
            """, paths: paths + ["Tests/FlowsTests/Old/OldTests.swift", "Tests/FlowsTests/Cases/Case.swift"])
    }

    @Test("D25: a Swift file a literal exclude: or resources: names is its test target's resource, and no nested one's")
    func literalExclusions() {
        let layout = Self.excluding()
        for path in ["Tests/FlowsTests/Old/OldTests.swift", "Tests/FlowsTests/Cases/Case.swift"] {
            #expect(layout.classify(path) == Self.reads(.resourceOrSnapshot, "FlowsTests"))
        }
        #expect(layout.classify("Tests/FlowsTests/FlowsTests.swift") == Self.reads(.test, "FlowsTests"))
        #expect(layout.classify("Tests/FlowsTests/Performance/FlowsPerformanceTests.swift")
            == Self.reads(.test, "FlowsPerformanceTests"))
        let line = "except: Swift files that a literal exclude: or resources: in Package.swift takes out of their "
            + "test target are not inventoried: Tests/FlowsTests/Cases/Case.swift, "
            + "Tests/FlowsTests/Old/OldTests.swift (D25)"
        #expect(layout.disclosures.last == line)
        #expect(DenyList.violations(in: line).isEmpty)
        // E90: the name of an excluded file is the other one's.
        let index = FileIDIndex(
            paths: ["Tests/FlowsTests/OldTests.swift", "Tests/FlowsTests/Old/OldTests.swift"], layout: layout
        )
        #expect(index.packagePath("FlowsTests/OldTests.swift", module: "FlowsTests")
            == "Tests/FlowsTests/OldTests.swift")
    }

    @Test("D25: the line names a file directly in Tests/, and no list is used where two read roots hold the file")
    func exclusionsAndOtherRoots() {
        func layout(_ more: String) -> SwiftPackageLayout {
            Self.layout("""
                import PackageDescription
                let targets: [Target] = [.testTarget(name: "KitTests", path: "Tests", exclude: ["Old.swift"]), \(more)]
                let package = Package(name: "Kit", targets: targets)
                """, paths: ["Tests/Old.swift", "Tests/New.swift", "Tests/Flows/Old.swift", "Tests/Flows/New.swift"])
        }
        let alone = layout("")
        #expect(alone.classify("Tests/Old.swift") == Self.reads(.resourceOrSnapshot, "KitTests"))
        #expect(alone.disclosures.last?.hasSuffix("are not inventoried: Tests/Old.swift (D25)") == true)
        // The outer target may take the file by its `sources:`, which are not read.
        let nested = layout(".testTarget(name: \"FlowsTests\", path: \"Tests/Flows\", exclude: [\"Old.swift\"])")
        #expect(nested.classify("Tests/Flows/Old.swift") == Self.reads(.test, "FlowsTests"))
        #expect(nested.classify("Tests/Old.swift") == Self.reads(.resourceOrSnapshot, "KitTests"))
        // One name read with two roots.
        let twice = layout(".testTarget(name: \"KitTests\", path: \"Tests/Flows\", exclude: [\"Old.swift\"])")
        #expect(twice.classify("Tests/Flows/Old.swift") == Self.reads(.test, "KitTests"))
    }

    @Test(
        "D25: no list is used when a call is not read, a second call has another one, or the manifest uses one",
        arguments: [
            (".testTarget(name: \"Gen\" + \"Tests\")", ""),
            (".testTarget(name: \"FlowsTests\", exclude: [\"Performance\"])", ""),
            (".testTarget(name: \"FlowsTests\", path: root, exclude: [])", ""),
            ("", "for target in targets { target.exclude.removeAll() }"),
        ]
    )
    func unusedExclusions(extra: String, trailer: String) {
        let layout = Self.excluding(extra, trailer: trailer)
        #expect(layout.classify("Tests/FlowsTests/Old/OldTests.swift") == Self.reads(.test, "FlowsTests"))
        #expect(layout.disclosures.allSatisfy { !$0.contains("not inventoried") })
    }

    @Test("D25: a factory named other than as a call leaves the read incomplete")
    func factoryReference() {
        let layout = Self.layout(Self.manifest(trailer: "let make = Target.testTarget"))
        #expect(layout.classify("Tests/Catalogs/Flows/extra_traps.swift") == Self.reads(.test, "Catalogs"))
    }

    @Test("D25: a written name or path, or a manifest's own target factory, leaves the plain convention",
          arguments: [
              "for target in targets where target.type == .test { target.path = \"Tests/\" + target.name }",
              "for target in targets { target.name += \"Suite\" }",
              "extension Target { static func testTarget(named name: String) -> Target { .testTarget(name: name) } }",
          ])
    func unread(trailer: String) {
        let layout = Self.layout(Self.manifest(trailer: trailer))
        #expect(layout.classify("Tests/FlowsTests/Performance/FlowsPerformanceTests.swift")
            == Self.reads(.test, "FlowsTests"))
        #expect(layout.classify("Tests/Catalogs/Flows/extra_traps.swift") == Self.reads(.test, "Catalogs"))
        #expect(layout.disclosures == [Self.fallbackLine])
        #expect(layout.testModules == ["Catalogs", "FlowsTests", "KitTestSupport"])
    }

    @Test("D25: a static manifest is read as D19 says, untouched by the refinement")
    func staticManifestUnchanged() {
        let manifest = """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(name: "Kit", targets: [
                .target(name: "Flows"),
                .testTarget(name: "FlowsTests", dependencies: ["Flows"], exclude: ["Performance"]),
                .testTarget(name: "FlowsPerfTests", dependencies: ["Flows"], path: "Tests/FlowsTests/Performance"),
            ])
            """
        let layout = SwiftPackageLayout.parse(manifest: manifest, paths: Self.paths)
        #expect(layout.targets != nil)
        #expect(layout.literalTargets == .unread)
        #expect(layout.classify("Tests/FlowsTests/Performance/FlowsPerformanceTests.swift")
            == Self.reads(.test, "FlowsPerfTests"))
    }
}
