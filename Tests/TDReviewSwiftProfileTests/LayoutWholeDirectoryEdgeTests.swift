import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D26's conditions one at a time: each layout here reads differently when its condition is left out.
@Suite("D26: each condition of the whole-directory rule")
struct LayoutWholeDirectoryEdgeTests {
    private typealias Layouts = LayoutWholeDirectoryTests

    private static func layout(
        _ manifest: String, _ paths: [String], unlisted: [String] = [], manifestName: String = "Package.swift"
    ) -> SwiftPackageLayout {
        SwiftPackageLayout.parse(manifest: manifest, paths: paths, unlisted: unlisted, manifestName: manifestName)
    }

    private static func root(of name: String, _ targets: String, _ paths: [String]) throws -> String {
        let declared = try #require(layout(Layouts.manifest(targets), paths).targets)
        return try #require(declared.first { $0.name == name }).root
    }

    /// Not static: `used` is a variable. Only the target calls differ.
    private static func dynamic(_ targets: String) -> String {
        """
        // swift-tools-version:5.9
        import PackageDescription
        let used: [Target.Dependency] = []
        let package = Package(name: "Kit", targets: [\(targets)])
        """
    }

    private static let dynamicTests = ".testTarget(name: \"KitTests\", dependencies: used)"

    // MARK: - Static manifests

    @Test("A system library counts in the group of regular targets, though its path: is elsewhere")
    func systemLibraryCounts() throws {
        let targets = "\(Layouts.pair), .systemLibrary(name: \"C\", path: \"C\")"
        let paths = ["Sources/A.swift", "Tests/T.swift", "C/module.modulemap"]
        #expect(try Self.root(of: "Kit", targets, paths) == "Sources/Kit")
        #expect(try Self.root(of: "KitTests", targets, paths) == "Tests")
    }

    @Test("A manifest with no tools version, or a misspelt one, gives no target a whole directory",
          arguments: ["", "// swift-tool-version:5.9\n"])
    func unreadableTools(firstLine: String) throws {
        let manifest = firstLine + """
            import PackageDescription
            let package = Package(name: "Kit", targets: [\(Layouts.pair)])
            """
        let layout = Self.layout(manifest, ["Sources/A.swift", "Tests/T.swift"])
        let roots = try #require(layout.targets).map(\.root).sorted()
        #expect(roots == ["Sources/Kit", "Tests/KitTests"])
    }

    @Test("A test target takes Sources/ when its exclude: names the other target's file")
    func excludedFile() throws {
        let targets = ".target(name: \"Kit\", path: \"Sources/Core\"), "
            + ".testTarget(name: \"KitTests\", exclude: [\"Core/A.swift\"])"
        #expect(try Self.root(of: "KitTests", targets, ["Sources/Core/A.swift", "Sources/T.swift"]) == "Sources")
    }

    /// SwiftPM accepts this package with both targets at `Sources`; D26 states the limit.
    @Test("Two targets that both take Sources/ and exclude each other's files: the test files read other")
    func twoWholeTargets() throws {
        let targets = ".target(name: \"Kit\", exclude: [\"T\"]), .testTarget(name: \"KitTests\", exclude: [\"Core\"])"
        let paths = ["Sources/Core/A.swift", "Sources/T/T.swift"]
        #expect(try Self.root(of: "Kit", targets, paths) == "Sources")
        #expect(try Self.root(of: "KitTests", targets, paths) == "Sources/KitTests")
        let layout = Self.layout(Layouts.manifest(targets), paths)
        #expect(layout.classify("Sources/Core/A.swift") == Layouts.reads(.production))
        #expect(layout.classify("Sources/T/T.swift") == Layouts.reads(.other))
    }

    @Test("Another target inside Tests/ does not move the lone test target out of it")
    func otherTargetInTests() throws {
        let targets = ".target(name: \"Support\", path: \"Tests/Support\"), .testTarget(name: \"KitTests\")"
        #expect(try Self.root(of: "KitTests", targets, ["Tests/Support/S.swift", "Tests/T.swift"]) == "Tests")
    }

    @Test("A test target's own path: \"Sources\" is kept beside another target there")
    func declaredPath() throws {
        let targets = "\(Layouts.kit), .testTarget(name: \"KitTests\", path: \"Sources\")"
        #expect(try Self.root(of: "KitTests", targets, ["Sources/Kit/A.swift", "Sources/T.swift"]) == "Sources")
    }

    @Test("Tests below a folder that the production target excludes are swapped (EX-3)")
    func testsBelowExcludedFolder() {
        let manifest = Layouts.manifest(
            ".target(name: \"Kit\", exclude: [\"Tests\"]), "
                + ".testTarget(name: \"KitTests\", path: \"Sources/Tests/KitTests\")"
        )
        let side = Layouts.side(manifest, ["Package.swift", "Sources/A.swift", "Sources/Tests/KitTests/T.swift"])
        #expect(ManifestDrift(base: side, head: side).gated.isEmpty)
    }

    @Test("A Tests/ that holds no listed file is the test directory still; a link there that leads nowhere is not")
    func testsWithoutFiles() {
        let paths = ["Lib/A.swift", "Sources/T.swift"]
        let manifest = Layouts.manifest(".target(name: \"Kit\", path: \"Lib\"), \(Layouts.kitTests)")
        func root(_ tree: TreeListing) -> String? {
            let unlisted = SwiftClassification.unlistedPaths(tree, packagePrefix: "")
            return Self.layout(manifest, paths, unlisted: unlisted).targets?.first { $0.name == "KitTests" }?.root
        }
        #expect(root(TreeListing(blobs: [:], gitlinks: ["Tests": "c"])) == "Tests")
        #expect(root(TreeListing(blobs: [:], unresolvedSymlinks: ["Tests"])) == "Sources")
    }

    // MARK: - The convention fallback (D25)

    @Test("The fallback counts a submodule or an unfollowed link as an entry too")
    func fallbackUnlisted() {
        let paths = ["Sources/A.swift", "Tests/Loose.swift"]
        let listed = Self.layout(Layouts.dynamic(), paths)
        #expect(listed.classify("Tests/Loose.swift") == Layouts.reads(.test, "KitTests"))
        let layout = Self.layout(Layouts.dynamic(), paths, unlisted: ["Tests/KitTests"])
        #expect(layout.classify("Tests/Loose.swift") == Layouts.reads(.other))
    }

    @Test("In the fallback, a file in a folder of Sources/ belongs to the target that has all of Sources/")
    func fallbackSubfolder() {
        let side = Layouts.side(Layouts.dynamic(), ["Package.swift", "Sources/Models/M.swift", "Tests/T.swift"])
        #expect(PackageTargets(side).productionRoots == ["Sources"])
    }

    @Test("The fallback says nothing of Tests/ when the lone test target is in Sources/")
    func fallbackTestsInSources() {
        let manifest = Self.dynamic(".target(name: \"Kit\", path: \"Lib\"), \(Self.dynamicTests)")
        let layout = Self.layout(manifest, ["Lib/A.swift", "Sources/T.swift"])
        #expect(layout.targets == nil)
        #expect(!layout.disclosures.contains { $0.contains("(D26)") })
    }

    @Test("In the fallback, the same name with a path: outside Tests/, or another target at Tests itself, is unclear",
          arguments: [
              ".testTarget(name: \"KitTests\", path: \"LinuxTests\")",
              ".target(name: \"Help\", path: \"Tests\")",
          ])
    func fallbackUnclear(other: String) {
        let layout = Self.layout("""
            // swift-tools-version:5.9
            import PackageDescription
            #if os(Linux)
            let extra: Target = \(other)
            #else
            let extra: Target = .testTarget(name: "KitTests")
            #endif
            let package = Package(name: "Kit", targets: [extra])
            """, ["Tests/T.swift", "LinuxTests/L.swift"])
        #expect(layout.targets == nil)
        #expect(layout.classify("Tests/T.swift") == Layouts.reads(.other))
        #expect(!layout.disclosures.contains(Layouts.wholeLine))
    }

    @Test("In the fallback, a file directly in Plugins/ is the lone plugin's")
    func fallbackPlugin() {
        let manifest = Layouts.dynamic("\n    .plugin(name: \"Gen\", capability: .buildTool()),")
        let layout = Self.layout(manifest, ["Sources/A.swift", "Plugins/G.swift", "Tests/T.swift"])
        #expect(layout.targets == nil)
        #expect(SwiftProductionDiff.module(of: "Plugins/G.swift", layout: layout) == "Gen")
    }

    @Test("In the fallback, calls with no .testTarget are not all the targets, so none takes a whole directory")
    func fallbackWithoutTests() {
        let manifest = Self.dynamic(".target(name: \"Kit\", dependencies: used)")
        let layout = Self.layout(manifest, ["Sources/A.swift", "Sources/Models/M.swift"])
        #expect(layout.targets == nil)
        #expect(SwiftProductionDiff.module(of: "Sources/Models/M.swift", layout: layout) == "Models")
    }

    @Test("In the fallback, a lone binary target does not take Sources/")
    func fallbackBinary() {
        let binary = ".binaryTarget(name: \"Bin\", url: \"https://example.com/Bin.zip\", checksum: \"0\")"
        let layout = Self.layout(
            Self.dynamic("\(binary), \(Self.dynamicTests)"), ["Sources/A.swift", "Tests/T.swift"]
        )
        #expect(layout.targets == nil)
        #expect(layout.classify("Tests/T.swift") == Layouts.reads(.test, "KitTests"))
        #expect(SwiftProductionDiff.module(of: "Sources/A.swift", layout: layout) == nil)
    }

    @Test("The fallback's line names the manifest that was read")
    func fallbackManifestName() {
        let name = "Package@swift-6.swift"
        let layout = Self.layout(Layouts.dynamic(), ["Sources/A.swift", "Tests/T.swift"], manifestName: name)
        let line = Layouts.wholeLine.replacing("Package.swift", with: name)
        #expect(layout.disclosures.contains(line))
    }
}
