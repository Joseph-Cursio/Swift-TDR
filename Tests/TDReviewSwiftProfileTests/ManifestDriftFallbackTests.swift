import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E86: what of an unchanged manifest that is not static still gates: a file-reading API (and
/// not a method's `contentsOf:` label), and, on the convention layout, a gated declared
/// test-support target, which every convention test target depends on.
@Suite("E86: unchanged non-static manifests, file reads and declared support under the fallback")
struct ManifestDriftFallbackTests {
    /// Not static (D19): the targets' `exclude:` is a top-level `let`, and an environment check
    /// appends a target at run time (E85).
    private static let manifest = """
        // swift-tools-version:5.9
        import PackageDescription
        import Foundation

        let excludedFilenames = ["CMakeLists.txt"]

        var package = Package(
            name: "Kit",
            targets: [
                .target(name: "Kit", exclude: excludedFilenames),
                .testTarget(name: "KitTests", dependencies: ["Kit"]),
                .testTarget(name: "OtherTests", dependencies: ["Kit"]),
            ]
        )

        if ProcessInfo.processInfo.environment["KIT_BENCH"] != nil {
            package.targets.append(contentsOf: [.executableTarget(name: "Bench", dependencies: ["Kit"])])
        }
        package.dependencies.append(contentsOf: [])
        """
    private static let paths = [
        "Package.swift", "Sources/Kit/Kit.swift", "Tests/KitTests/KitTests.swift", "Tests/OtherTests/OtherTests.swift",
    ]

    private static func side(
        _ manifest: String = manifest, paths: [String] = paths, declarations: ClassificationDeclarations = .empty
    ) -> SwiftPackageSide {
        SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths, declarations: declarations),
            manifest: manifest, manifestName: "Package.swift", paths: paths
        )
    }

    @Test("E86: append(contentsOf:) reads no file, so an unchanged non-static manifest using it gates nothing")
    func appendContentsOfIsNotARead() {
        let digest = ManifestDigest(Self.manifest)
        #expect(!digest.isStatic)
        #expect(!digest.readsFiles)
        let drift = ManifestDrift(base: Self.side(), head: Self.side())
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.packageLevelDetail == nil)
        #expect(drift.gated.isEmpty)
        #expect(drift.unreadButUnchanged)
    }

    @Test("E86: a method's contentsOf: label is not a file read",
          arguments: [
              "var xs = [1]\nxs.append(contentsOf: [2])",
              "var xs = [1]\nxs.insert(contentsOf: [2], at: 0)",
              "var xs = [1]\nxs.replaceSubrange(0..<1, with: [2])\nlet add = xs.append(contentsOf:)",
              "let note = \"String(contentsOf: url) FileManager\"",
          ])
    func notAFileRead(code: String) {
        #expect(!ManifestDigest(Self.manifest + "\n" + code).readsFiles)
    }

    @Test("E86: an initializer reading a file, or any use of FileManager, is a file read",
          arguments: [
              "let text = try? String(contentsOf: URL(fileURLWithPath: \"targets.txt\"))",
              "let data = try? Data.init(contentsOf: URL(fileURLWithPath: \"targets.txt\"))",
              "let text = try? Foundation.NSString(contentsOfFile: \"targets.txt\")",
              "let text: String? = try? .init(contentsOfFile: \"targets.txt\", encoding: .utf8)",
              "let data = try? Foundation.Data(contentsOf: URL(fileURLWithPath: \"targets.txt\"))",
              "let read = String.init(contentsOf:)",
              "let manager = Foundation.FileManager.default",
              "func names(_ manager: FileManager) -> [String] { [] }",
          ])
    func fileRead(code: String) {
        #expect(ManifestDigest(Self.manifest + "\n" + code).readsFiles)
    }

    @Test("E86: under the fallback a declared support target is a dependency of every convention test target")
    func declaredSupportDependents() {
        let declarations = ClassificationDeclarations(testSupport: ["TestHelpers"])
        let side = Self.side(paths: Self.paths + ["Sources/TestHelpers/Helpers.swift"], declarations: declarations)
        let targets = PackageTargets(side)
        #expect(targets.support["TestHelpers"]?.dependentTestModules == ["KitTests", "OtherTests"])
        #expect(RepairScope(targets).dependents(ofSupportFile: "Sources/TestHelpers/Helpers.swift")
            == ["KitTests", "OtherTests"])
    }

    @Test("E86: under the fallback a gated declared support target gates every convention test target")
    func gatedDeclaredSupport() {
        let declarations = ClassificationDeclarations(testSupport: ["TestHelpers"])
        let base = Self.side(declarations: declarations)
        let head = Self.side(paths: Self.paths + ["Sources/TestHelpers/Helpers.swift"], declarations: declarations)
        let drift = ManifestDrift(base: base, head: head)
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated == [
            "KitTests": "support-declaration", "OtherTests": "support-declaration", "TestHelpers": "target-missing",
        ])
        let plan = OverlayPlan(production: base, tests: head, gated: drift.gated)
        #expect(plan.swapRoots.isEmpty)
        #expect(plan.emptiedRoots == ["Tests/KitTests", "Tests/OtherTests"])
    }
}
