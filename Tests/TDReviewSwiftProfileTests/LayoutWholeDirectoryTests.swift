import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D26: a target without `path:` that is the only one of its group takes the whole predefined directory,
/// as SwiftPM's `findPath(for:)` has it. Each layout here was given to `swift package describe` (Swift 6.4),
/// and the expected roots are the ones it printed, or it refused the package.
@Suite("D26: a lone target takes the whole of Sources/ or Tests/")
struct LayoutWholeDirectoryTests {
    static let kit = ".target(name: \"Kit\")"
    static let kitTests = ".testTarget(name: \"KitTests\", dependencies: [\"Kit\"])"
    static let pair = "\(kit), \(kitTests)"

    static func manifest(_ targets: String, tools: String = "5.9", trailer: String = "") -> String {
        """
        // swift-tools-version:\(tools)
        import PackageDescription
        let package = Package(name: "Kit", targets: [\(targets)])
        \(trailer)
        """
    }

    private static func layout(_ manifest: String, _ paths: [String]) -> SwiftPackageLayout {
        SwiftPackageLayout.parse(manifest: manifest, paths: paths)
    }

    private static func roots(_ layout: SwiftPackageLayout) throws -> [String: String] {
        Dictionary(uniqueKeysWithValues: try #require(layout.targets).map { ($0.name, $0.root) })
    }

    static func reads(_ pathClass: PathClass, _ module: String? = nil) -> SwiftPathClassification {
        SwiftPathClassification(pathClass: pathClass, module: module)
    }

    static func side(_ manifest: String, _ paths: [String]) -> SwiftPackageSide {
        SwiftPackageSide(
            layout: layout(manifest, paths), manifest: manifest, manifestName: "Package.swift", paths: paths
        )
    }

    @Test("Files directly in Sources/ and Tests/ are the lone targets', and the tests are inventoried")
    func filesDirectlyInside() throws {
        let layout = Self.layout(Self.manifest(Self.pair), ["Sources/Flat.swift", "Tests/FlatTests.swift"])
        #expect(try Self.roots(layout) == ["Kit": "Sources", "KitTests": "Tests"])
        #expect(layout.classify("Sources/Flat.swift") == Self.reads(.production))
        #expect(layout.classify("Tests/FlatTests.swift") == Self.reads(.test, "KitTests"))
        #expect(layout.classify("Tests/case.json") == Self.reads(.resourceOrSnapshot, "KitTests"))
        #expect(SwiftProductionDiff.module(of: "Sources/Flat.swift", layout: layout) == "Kit")
        let file = SourceFile(path: "Tests/FlatTests.swift", contents: "import Testing\n@Test func flat() {}\n")
        let snapshot = SwiftTestInventory.snapshot(of: [file], layout: layout)
        #expect(snapshot.entries.map(\.key.module) == ["KitTests"])
    }

    @Test("The rule reads the directory's entries: a folder with the target's name wins, any other is inside",
          arguments: [
              (["Sources/Core/A.swift", "Tests/Unit/T.swift"], ["Kit": "Sources", "KitTests": "Tests"]),
              (
                  ["Sources/Kit/A.swift", "Sources/Loose.swift", "Tests/KitTests/T.swift", "Tests/Loose.swift"],
                  ["Kit": "Sources/Kit", "KitTests": "Tests/KitTests"]
              ),
              (["src/A.swift", "Tests/T.swift"], ["Kit": "src", "KitTests": "Tests"]),
              // SwiftPM compares names by case.
              (["Sources/kit/A.swift", "Tests/T.swift"], ["Kit": "Sources", "KitTests": "Tests"]),
              // Nothing there yet: the place SwiftPM names first in its message.
              ([], ["Kit": "Sources/Kit", "KitTests": "Tests/KitTests"]),
          ])
    func entries(paths: [String], expected: [String: String]) throws {
        #expect(try Self.roots(Self.layout(Self.manifest(Self.pair), paths)) == expected)
    }

    @Test("Before tools version 5.9 SwiftPM refuses such a package, and its files are no target's",
          arguments: ["5.8", "5.8.9", "5.0", "4.2"])
    func olderTools(tools: String) throws {
        let layout = Self.layout(
            Self.manifest(Self.pair, tools: tools), ["Sources/Flat.swift", "Tests/FlatTests.swift"]
        )
        #expect(try Self.roots(layout) == ["Kit": "Sources/Kit", "KitTests": "Tests/KitTests"])
        #expect(layout.classify("Sources/Flat.swift") == Self.reads(.other))
        #expect(layout.classify("Tests/FlatTests.swift") == Self.reads(.other))
    }

    @Test("Every target of the group counts, one with a path: and a binary one included; other groups do not",
          arguments: [
              ("\(pair), .target(name: \"B\", path: \"Lib\")", "Sources/Kit", "Tests"),
              ("\(pair), .executableTarget(name: \"tool\")", "Sources/Kit", "Tests"),
              ("\(pair), .macro(name: \"M\", path: \"Macros\")", "Sources/Kit", "Tests"),
              ("\(pair), .binaryTarget(name: \"Bin\", path: \"Bin.xcframework\")", "Sources/Kit", "Tests"),
              ("\(pair), .testTarget(name: \"UITests\", path: \"UI\")", "Sources", "Tests/KitTests"),
              ("\(pair), .plugin(name: \"Gen\", capability: .buildTool())", "Sources", "Tests"),
          ])
    func severalTargets(targets: String, kit: String, tests: String) throws {
        let paths = ["Sources/A.swift", "Tests/T.swift", "Plugins/G.swift", "Lib/B.swift", "UI/U.swift"]
        let roots = try Self.roots(Self.layout(Self.manifest(targets), paths))
        #expect(roots["Kit"] == kit)
        #expect(roots["KitTests"] == tests)
        #expect(roots["Gen"] == nil || roots["Gen"] == "Plugins")
    }

    @Test("A target appended after Package(...) counts too (E85)")
    func appendedTarget() throws {
        let trailer = "package.targets.append(.target(name: \"B\", path: \"Lib\"))"
        let layout = Self.layout(Self.manifest(Self.pair, trailer: trailer), ["Sources/A.swift", "Tests/T.swift"])
        #expect(try Self.roots(layout)["Kit"] == "Sources/Kit")
    }

    @Test("exclude: and resources: are relative to the whole directory")
    func listsAreRelative() {
        let tests = ".testTarget(name: \"KitTests\", exclude: [\"Old\"], resources: [.copy(\"Data\")])"
        let layout = Self.layout(
            Self.manifest("\(Self.kit), \(tests)"),
            ["Sources/A.swift", "Tests/T.swift", "Tests/Old/O.swift", "Tests/Data/D.swift"]
        )
        #expect(layout.classify("Tests/T.swift") == Self.reads(.test, "KitTests"))
        #expect(layout.classify("Tests/Old/O.swift") == Self.reads(.resourceOrSnapshot, "KitTests"))
        #expect(layout.classify("Tests/Data/D.swift") == Self.reads(.resourceOrSnapshot, "KitTests"))
    }

    @Test("Without Tests/, a test target takes Sources/ only where no other target is, so sources stay production")
    func testsInSources() throws {
        let apart = Self.layout(
            Self.manifest(".target(name: \"Kit\", path: \"Lib\"), \(Self.kitTests)"),
            ["Lib/A.swift", "Sources/T.swift"]
        )
        #expect(try Self.roots(apart) == ["Kit": "Lib", "KitTests": "Sources"])
        #expect(apart.classify("Sources/T.swift") == Self.reads(.test, "KitTests"))
        // SwiftPM refuses these two (overlapping sources).
        for path in ["Sources/A.swift", "Sources/Kit/A.swift"] {
            let layout = Self.layout(Self.manifest(Self.pair), [path])
            #expect(layout.classify(path) == Self.reads(.production))
            #expect(try Self.roots(layout)["KitTests"] == "Sources/KitTests")
        }
        let excluding = Self.layout(
            Self.manifest(
                ".target(name: \"Kit\", path: \"Sources/Core\"), .testTarget(name: \"KitTests\", exclude: [\"Core\"])"
            ),
            ["Sources/Core/A.swift", "Sources/T.swift"]
        )
        #expect(excluding.classify("Sources/T.swift") == Self.reads(.test, "KitTests"))
        #expect(excluding.classify("Sources/Core/A.swift") == Self.reads(.production))
    }

    @Test("A folder SwiftPM sees but TD-Review lists no file of, a submodule or an unfollowed link, is an entry too")
    func unlistedEntries() throws {
        let layout = SwiftPackageLayout.parse(
            manifest: Self.manifest(Self.pair),
            paths: ["Sources/Loose.swift", "Tests/Loose.swift"],
            unlisted: ["Sources/Kit", "Tests/KitTests"]
        )
        #expect(try Self.roots(layout) == ["Kit": "Sources/Kit", "KitTests": "Tests/KitTests"])
        #expect(layout.classify("Tests/Loose.swift") == Self.reads(.other))
    }

    @Test("A submodule at Tests/KitTests is an entry TD-Review lists no file of")
    func submodule() throws {
        let tree = TreeListing(
            blobs: ["Package.swift": "", "Sources/A.swift": "a", "Tests/Loose.swift": "b"],
            gitlinks: ["Tests/KitTests": "c"]
        )
        #expect(SwiftClassification.unlistedPaths(tree, packagePrefix: "") == ["Tests/KitTests"])
        #expect(SwiftClassification.unlistedPaths(tree, packagePrefix: "Tests") == ["KitTests"])
    }

    @Test("A system library inside Sources/ shares no source file with a test target that takes the directory")
    func systemLibraryInside() throws {
        let layout = Self.layout(
            Self.manifest(".systemLibrary(name: \"CZ\", path: \"Sources/CZ\"), .testTarget(name: \"KitTests\")"),
            ["Sources/CZ/module.modulemap", "Sources/T.swift"]
        )
        #expect(layout.classify("Sources/T.swift") == Self.reads(.test, "KitTests"))
        #expect(layout.classify("Sources/CZ/module.modulemap") == Self.reads(.production))
    }

    @Test("A system library and a test target that would both take Sources/: the test files are tests",
          arguments: ["CZ", "Sys"])
    func systemLibraryBeside(library: String) {
        let layout = Self.layout(
            Self.manifest(".systemLibrary(name: \"\(library)\"), .testTarget(name: \"KitTests\")"),
            ["Sources/T.swift", "Sources/module.modulemap"]
        )
        #expect(layout.classify("Sources/T.swift") == Self.reads(.test, "KitTests"))
    }

    // MARK: - The convention fallback (D25)

    /// Not static: a dependency list is a variable. Every target call is read all the same.
    static func dynamic(_ extra: String = "", tools: String = "5.9") -> String {
        """
        // swift-tools-version:\(tools)
        import PackageDescription
        let used: [Target.Dependency] = ["Kit"]
        let package = Package(name: "Kit", targets: [
            .target(name: "Kit"),
            .testTarget(name: "KitTests", dependencies: used),\(extra)
        ])
        """
    }

    private static let flat = ["Package.swift", "Sources/Flat.swift", "Tests/FlatTests.swift", "Tests/Unit/U.swift"]

    static let wholeLine = "except: KitTests, the only test target in Package.swift, has no directory of its own in "
        + "Tests/, so every file there is its (D26)"

    @Test("A manifest that is not static, with every target call read, roots its lone targets alike")
    func fallback() {
        let layout = Self.layout(Self.dynamic(), Self.flat)
        #expect(layout.targets == nil)
        #expect(layout.classify("Tests/FlatTests.swift") == Self.reads(.test, "KitTests"))
        #expect(layout.classify("Tests/Unit/U.swift") == Self.reads(.test, "KitTests"))
        #expect(layout.classify("Sources/Flat.swift") == Self.reads(.production))
        #expect(layout.testModules == ["KitTests"])
        #expect(layout.disclosures == [LayoutLiteralTargetsTests.fallbackLine, Self.wholeLine])
        #expect(DenyList.violations(in: Self.wholeLine).isEmpty)
        // The module of production files, for linkage and the module scans.
        for path in ["Sources/Flat.swift", "Sources/Models/M.swift"] {
            #expect(SwiftProductionDiff.module(of: path, layout: layout) == "Kit")
            #expect(layout.target(building: path) == "Kit")
        }
        // An asset catalogue directly in the target's root is one resource.
        #expect(layout.classify("Sources/Media.xcassets/Contents.json") == Self.reads(.production))
        let targets = PackageTargets(Self.side(Self.dynamic(), Self.flat))
        #expect(targets.tests.mapValues(\.root) == ["KitTests": "Tests"])
        #expect(targets.productionRoots == ["Sources"])
    }

    @Test("The fallback keeps the convention for old tools, a second target of the group, or a call it cannot read",
          arguments: [
              dynamic(tools: "5.8"),
              dynamic("\n    .testTarget(name: \"UITests\", path: \"UI\"), .target(name: \"B\", path: \"Lib\"),"),
              dynamic("\n    .testTarget(name: \"Gen\" + \"Tests\"),"),
          ])
    func fallbackKeepsConvention(manifest: String) {
        let layout = Self.layout(manifest, Self.flat)
        #expect(layout.classify("Tests/FlatTests.swift") == Self.reads(.other))
        #expect(SwiftProductionDiff.module(of: "Sources/Flat.swift", layout: layout) == nil)
        #expect(SwiftProductionDiff.module(of: "Sources/Models/M.swift", layout: layout) == "Models")
        #expect(!layout.disclosures.contains(Self.wholeLine))
    }

    @Test("In the fallback, one name in both branches of an #if is one target; two names are two")
    func fallbackBranches() {
        func layout(_ other: String) -> SwiftPackageLayout {
            Self.layout("""
                // swift-tools-version:6.0
                import PackageDescription
                #if os(Linux)
                let tests: Target = .testTarget(name: "KitTests", dependencies: ["Kit"])
                #else
                let tests: Target = .testTarget(name: "\(other)")
                #endif
                let package = Package(name: "Kit", targets: [.target(name: "Kit"), tests])
                """, Self.flat)
        }
        #expect(layout("KitTests").classify("Tests/FlatTests.swift") == Self.reads(.test, "KitTests"))
        #expect(layout("MacTests").classify("Tests/FlatTests.swift") == Self.reads(.other))
    }

    @Test("In the fallback, a path: for the same name in another branch, or another target inside Tests/, is unclear",
          arguments: [
              (".testTarget(name: \"KitTests\", path: \"Tests/Linux\")", ".testTarget(name: \"KitTests\")"),
              (".testTarget(name: \"KitTests\")", ".testTarget(name: \"KitTests\", path: \"Tests/Linux\")"),
              (".testTarget(name: \"KitTests\")", ".target(name: \"Help\", path: \"Tests/Help\")"),
          ])
    func fallbackUnclear(first: String, second: String) {
        let layout = Self.layout("""
            // swift-tools-version:5.9
            import PackageDescription
            #if os(Linux)
            let extra: Target = \(first)
            #else
            let extra: Target = \(second)
            #endif
            let package = Package(name: "Kit", targets: [extra])
            """, ["Tests/T.swift", "Tests/Unit/U.swift", "Tests/Linux/L.swift", "Tests/Help/H.swift"])
        #expect(layout.classify("Tests/T.swift") == Self.reads(.other))
        #expect(layout.classify("Tests/Unit/U.swift") == Self.reads(.other))
        #expect(!layout.disclosures.contains(Self.wholeLine))
        let line = "files under Tests/ whose target TD-Review cannot tell from Package.swift read other: "
        #expect(layout.disclosures.contains { $0.hasPrefix(line) && $0.hasSuffix("Tests/Unit (D26)") })
        #expect(!layout.disclosures.contains { $0.contains("can hold") })
        #expect(layout.disclosures.allSatisfy { DenyList.violations(in: $0).isEmpty })
    }

    @Test("In the fallback, a folder with the target's name wins")
    func fallbackNamedFolder() {
        let paths = ["Sources/Kit/A.swift", "Tests/KitTests/T.swift", "Tests/Loose.swift"]
        let layout = Self.layout(Self.dynamic(), paths)
        #expect(layout.classify("Tests/KitTests/T.swift") == Self.reads(.test, "KitTests"))
        #expect(layout.classify("Tests/Loose.swift") == Self.reads(.other))
        #expect(layout.disclosures == [LayoutLiteralTargetsTests.fallbackLine])
    }
}
