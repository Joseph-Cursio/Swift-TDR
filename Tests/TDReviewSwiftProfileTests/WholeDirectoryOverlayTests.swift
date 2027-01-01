import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// D26, SW-8, SW-9, EX-3, EX-4: the hybrid arms of a package whose lone test target can take the whole of `Tests/`.
@Suite("D26: overlay, gates and repair where a lone target takes a whole directory")
struct WholeDirectoryOverlayTests {
    private typealias Layouts = LayoutWholeDirectoryTests

    @Test("The overlay swaps the whole of Tests/")
    func overlay() {
        let manifest = Layouts.manifest(Layouts.pair)
        let base = Layouts.side(manifest, ["Package.swift", "Sources/Flat.swift", "Tests/FlatTests.swift"])
        let head = Layouts.side(
            manifest, ["Package.swift", "Sources/Flat.swift", "Tests/FlatTests.swift", "Tests/More.swift"]
        )
        let drift = ManifestDrift(base: base, head: head)
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated.isEmpty)
        let plan = OverlayPlan(production: base, tests: head, gated: drift.gated)
        #expect(plan.swapRoots == ["Tests"])
        #expect(plan.loosePaths.isEmpty)
    }

    @Test("Tests that moved into their target's folder, or out of it, are swapped with all of Tests/, not gated",
          arguments: [false, true])
    func movedTests(dynamic: Bool) {
        let manifest = dynamic ? Layouts.dynamic() : Layouts.manifest(Layouts.pair)
        let flat = Layouts.side(manifest, ["Package.swift", "Sources/Flat.swift", "Tests/FlatTests.swift"])
        let nested = Layouts.side(manifest, ["Package.swift", "Sources/Flat.swift", "Tests/KitTests/FlatTests.swift"])
        for (production, tests, held) in [(flat, nested, "Tests/KitTests"), (nested, flat, "Tests")] {
            let drift = ManifestDrift(base: production, head: tests)
            #expect(drift.packageLevel.isEmpty)
            #expect(drift.gated.isEmpty)
            let plan = OverlayPlan(production: production, tests: tests, gated: drift.gated)
            #expect(plan.swapRoots == ["Tests"])
            #expect(plan.swappedTargets == ["KitTests"])
            #expect(plan.emptiedRoots.isEmpty)
            #expect(plan.loosePaths.isEmpty)
            // An empty Tests/KitTests would become the target's root in the hybrid.
            #expect(plan.requiredDirectories == [held])
        }
    }

    @Test("A target whose root moves in any other way is still gated (SW-9)")
    func otherMoves() {
        let manifest = Layouts.manifest(".target(name: \"Kit\", path: \"Lib\"), \(Layouts.kitTests)")
        let old = Layouts.side(manifest, ["Package.swift", "Lib/A.swift", "Sources/T.swift"])
        let new = Layouts.side(manifest, ["Package.swift", "Lib/A.swift", "Tests/T.swift"])
        #expect(ManifestDrift(base: old, head: new).gated == ["KitTests": "root"])
    }

    @Test("Tests in a folder of Sources/ that the target around it excludes are swapped (EX-3)")
    func excludedTestFolder() {
        let paths = ["Package.swift", "Sources/A.swift", "Sources/KitTests/T.swift"]
        func gates(_ exclude: String) -> [String: String] {
            let manifest = Layouts.manifest(".target(name: \"Kit\"\(exclude)), \(Layouts.kitTests)")
            let package = Layouts.side(manifest, paths)
            #expect(package.layout.classify("Sources/KitTests/T.swift") == Layouts.reads(.test, "KitTests"))
            return ManifestDrift(base: package, head: package).gated
        }
        #expect(gates(", exclude: [\"KitTests\"]").isEmpty)
        #expect(gates(", exclude: [\"Kit\"]") == ["KitTests": "overlay"])
        #expect(gates("") == ["KitTests": "overlay"])
    }

    @Test("Repair keeps the files of a production target inside Tests/ (EX-4), and its tests are not swapped (EX-3)")
    func productionInsideTests() {
        let manifest = """
            // swift-tools-version:5.9
            import PackageDescription
            let package = Package(name: "Kit", products: [.library(name: "TestKit", targets: ["TestKit"])], targets: [
                .target(name: "TestKit", path: "Tests/TestKit"),
                .testTarget(name: "KitTests", dependencies: ["TestKit"], exclude: ["TestKit"]),
            ])
            """
        let side = Layouts.side(manifest, ["Package.swift", "Tests/T.swift", "Tests/TestKit/H.swift"])
        #expect(side.layout.classify("Tests/T.swift") == Layouts.reads(.test, "KitTests"))
        let scope = RepairScope(PackageTargets(side))
        #expect(scope.isExcludable("Tests/T.swift"))
        #expect(!scope.isExcludable("Tests/TestKit/H.swift"))
        #expect(ManifestDrift(base: side, head: side).gated == ["KitTests": "overlay"])
    }
}
