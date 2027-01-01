import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-9, EX-3, EX-4: manifest drift, the overlay plan and DNC context.
@Suite("Hybrid workspaces: manifest drift, overlay plan, DNC context")
struct HybridOverlayTests {
    private static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Lib",
            products: [.library(name: "Lib", targets: ["Lib"])],
            targets: [
                .target(name: "Lib"),
                .target(name: "Helpers", dependencies: ["Lib"]),
                .testTarget(name: "LibTests", dependencies: ["Lib", "Helpers"]),
                .testTarget(name: "OtherTests", dependencies: ["Lib"]),
            ]
        )
        """
    private static let paths = [
        "Package.swift", "Sources/Lib/Lib.swift", "Sources/Helpers/H.swift",
        "Tests/LibTests/A.swift", "Tests/OtherTests/B.swift", "Tests/Fixtures/data.json",
    ]

    private static func side(_ manifest: String, paths: [String] = paths) -> SwiftPackageSide {
        SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths), manifest: manifest,
            manifestName: "Package.swift", paths: paths
        )
    }

    @Test("Comments, whitespace, a dependency bump and an empty plugins: list do not gate")
    func noDrift() {
        let other = ".testTarget(name: \"OtherTests\", dependencies: [\"Lib\"])"
        let head = Self.manifest
            .replacingOccurrences(of: "name: \"Lib\",\n", with: "name: \"Lib\", // the library\n")
            .replacingOccurrences(of: other, with: other.dropLast() + ", plugins: [])")
        let drift = ManifestDrift(base: Self.side(Self.manifest), head: Self.side(head))
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated.isEmpty)
    }

    @Test("A test-support declaration change gates it and its dependents; a head-only target is missing")
    func targetGates() {
        let helpers = ".target(name: \"Helpers\", dependencies: [\"Lib\"])"
        let head = Self.manifest
            .replacingOccurrences(of: helpers, with: helpers.dropLast() + ", swiftSettings: [.define(\"X\")])")
            .replacingOccurrences(of: "    ]\n)", with: "        .testTarget(name: \"NewTests\"),\n    ]\n)")
        let headSide = Self.side(head, paths: Self.paths + ["Tests/NewTests/N.swift"])
        let drift = ManifestDrift(base: Self.side(Self.manifest), head: headSide)
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated == [
            "Helpers": "target-declaration", "LibTests": "support-declaration", "NewTests": "target-missing",
        ])
    }

    @Test("Tools version, platforms and code outside Package(...) gate every hybrid cell; a dynamic manifest too")
    func packageLevel() {
        let tools = Self.manifest.replacingOccurrences(of: "6.0", with: "6.1")
        #expect(ManifestDrift(base: Self.side(Self.manifest), head: Self.side(tools)).packageLevel == ["tools version"])
        let outside = Self.manifest + "\nlet shared = 1\n"
        #expect(ManifestDrift(base: Self.side(Self.manifest), head: Self.side(outside)).packageLevel
            == ["code outside Package(...)"])
        let dynamic = Self.manifest + "\nlet root = FileManager.default.currentDirectoryPath\n"
        #expect(ManifestDrift(base: Self.side(dynamic), head: Self.side(dynamic)).packageLevel.count == 1)
        #expect(ManifestDigest.toolsVersion("// swift-tools-version: 6.0.0\n") == "6.0")
    }

    @Test("The plan swaps the non-gated test and support roots and loose Tests/ files, and empties gated ones")
    func plan() {
        let side = Self.side(Self.manifest)
        let plan = OverlayPlan(production: side, tests: side, gated: ["OtherTests": "target-declaration"])
        #expect(plan.swapRoots == ["Sources/Helpers", "Tests/LibTests"])
        #expect(plan.swappedTargets == ["Helpers", "LibTests"])
        #expect(plan.emptiedRoots == ["Tests/OtherTests"])
        #expect(plan.loosePaths == ["Tests/Fixtures/data.json"])
        #expect(plan.summary.gated == [GatedTarget(name: "OtherTests", reason: "target-declaration")])
    }

    @Test("DNC context: the enclosing type's header, stored properties and init, not helpers or siblings")
    func context() {
        let source = """
            import Testing
            @Suite("S")
            struct S {
                let fixture = Fixture()
                init() {}
                func helper() {}
                @Test func a() {}
            }
            @Test func free() {}
            """
        let spans = DNCContextFinder.context(ofTestAt: 7, in: source)
        #expect(spans == [LineSpan(start: 2, end: 3), LineSpan(start: 4, end: 4), LineSpan(start: 5, end: 5)])
        #expect(DNCContextFinder.context(ofTestAt: 9, in: source).isEmpty)
        let unit = DNCAssignment.outcome(file: "f", spans: spans, excluded: ["f"], diagnosticLines: ["f": [4]])
        #expect(unit == .dncUnit)
        #expect(DNCAssignment.outcome(file: "f", spans: spans, excluded: ["f"], diagnosticLines: ["f": [6]])
            == .dncCollateral)
        #expect(DNCAssignment.outcome(file: "g", spans: spans, excluded: ["f"], diagnosticLines: [:]) == nil)
    }

    @Test("EX-2: selections are joined into sorted alternations under the byte limit, never empty")
    func batches() throws {
        #expect(SwiftTestFilter.batches([]).isEmpty)
        #expect(SwiftTestFilter.batches(["^b$", "^a$", "^a$"]) == ["^a$|^b$"])
        #expect(SwiftTestFilter.batches(["^aaaa$", "^bbbb$", "^cccc$"], limit: 13) == ["^aaaa$|^bbbb$", "^cccc$"])
        let regex = try NSRegularExpression(pattern: SwiftTestFilter.batches(["^M\\.a\\(\\)$", "^M\\.b\\(\\)$"])[0])
        for (id, hit) in [("M.a()", true), ("M.b()", true), ("M.ab()", false)] {
            #expect((regex.firstMatch(in: id, range: NSRange(id.startIndex..., in: id)) != nil) == hit)
        }
    }
}
