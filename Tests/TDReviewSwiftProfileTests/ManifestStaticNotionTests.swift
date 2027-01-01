import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// E91 (issue #11): one notion of a static manifest for the layout, its header line, the overlay and
/// SW-9's drift gate, on swift-async-algorithms' manifest shape (an environment-conditioned block
/// that only changes dependencies), changed between base and head.
@Suite("E91: one notion of a static manifest, on swift-async-algorithms' shape")
struct ManifestStaticNotionTests {
    private typealias Fixture = AsyncAlgorithmsManifestFixture

    /// The drift from the fixture to `head`.
    private static func drift(
        to head: String, paths headPaths: [String] = Fixture.paths
    ) -> ManifestDrift {
        ManifestDrift(
            base: Fixture.side(Fixture.manifest),
            head: Fixture.side(head, paths: headPaths)
        )
    }

    @Test("E91: the digest's static is the layout's, environment reads or not")
    func oneNotion() {
        #expect(Fixture.appendsTarget != Fixture.manifest)
        let manifests = [
            Fixture.manifest,
            Fixture.appendsTarget,
            Fixture.manifest + "\nlet home = ProcessInfo.processInfo.environment[\"HOME\"]\n",
            Fixture.manifest + "\nlet here = FileManager.default.currentDirectoryPath\n",
            Fixture.manifest.replacingOccurrences(
                of: "exclude: [\"NNNN-async-streaming.md\"]", with: "exclude: excluded"
            ),
        ]
        for text in manifests {
            #expect(ManifestDigest(text).isStatic == (SwiftPackageLayout.parse(manifest: text).targets != nil))
        }
        #expect(ManifestDigest(Fixture.manifest).isStatic)
        #expect(!ManifestDigest(Fixture.manifest).readsFiles)
        #expect(!ManifestDigest(Fixture.appendsTarget).isStatic)
    }

    @Test("E91: unchanged, the targets were read: no package-level gate and no 'not static' header line")
    func unchanged() throws {
        let side = Fixture.side(Fixture.manifest)
        let targets = try #require(side.layout.targets)
        #expect(targets.filter { $0.kind == .testSupport }.map(\.name).sorted()
            == ["AsyncAlgorithms_XCTest", "AsyncSequenceValidation", "_CAsyncSequenceValidationSupport"])
        let drift = ManifestDrift(base: side, head: side)
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated.isEmpty)
        #expect(!drift.unreadButUnchanged)
        let header = side.layout.disclosures + SwiftMatrixPipeline.manifestDisclosures(drift, swapped: [.r01, .r10])
        #expect(header.contains(SwiftPackageLayout.staticManifestDisclosure(for: "Package.swift")))
        #expect(!header.contains(SwiftMatrixPipeline.unchangedManifestDisclosure))
        let plan = OverlayPlan(production: side, tests: side, gated: drift.gated)
        #expect(Set(plan.swapRoots) == [
            "Sources/AsyncAlgorithms_XCTest", "Sources/AsyncSequenceValidation",
            "Sources/_CAsyncSequenceValidationSupport", "Tests/AsyncAlgorithmsTests", "Tests/AsyncStreamingTests",
        ])
        #expect(plan.emptiedRoots.isEmpty)
    }

    @Test("E91: a test target's declaration changed: that target is gated, not every hybrid cell (SW-9)")
    func testTargetChanged() {
        let head = Fixture.manifest.replacingOccurrences(
            of: "dependencies: [\"AsyncStreaming\"],",
            with: "dependencies: [\"AsyncStreaming\"],\n      exclude: [\"Fixtures\"],"
        )
        let drift = Self.drift(to: head)
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.packageLevelDetail == nil)
        #expect(drift.gated == ["AsyncStreamingTests": "target-declaration"])
        let plan = OverlayPlan(
            production: Fixture.side(Fixture.manifest), tests: Fixture.side(head), gated: drift.gated
        )
        #expect(plan.emptiedRoots == ["Tests/AsyncStreamingTests"])
        #expect(plan.swappedTargets.contains("AsyncAlgorithmsTests"))
    }

    @Test("E91: a changed test-support target under Sources/ gates the test targets behind it")
    func supportChanged() {
        let head = Fixture.manifest.replacingOccurrences(
            of: "dependencies: [\"AsyncAlgorithms\", \"AsyncSequenceValidation\"],",
            with: "dependencies: [\"AsyncAlgorithms\", \"AsyncSequenceValidation\", \"AsyncStreaming\"],"
        )
        let drift = Self.drift(to: head)
        #expect(drift.packageLevel.isEmpty)
        // E27: the support targets whose only test target is gated are not swapped either.
        #expect(drift.gated == [
            "AsyncAlgorithms_XCTest": "target-declaration", "AsyncAlgorithmsTests": "support-declaration",
            "AsyncSequenceValidation": "support-declaration", "_CAsyncSequenceValidationSupport": "support-declaration",
        ])
    }

    @Test("E91: a test target added at head is target-missing, nothing more")
    func testTargetAdded() {
        let head = Fixture.manifest.replacingOccurrences(
            of: "  ]\n)\n",
            with: "    .testTarget(name: \"AsyncChannelTests\", dependencies: [\"AsyncAlgorithms\"]),\n  ]\n)\n"
        )
        #expect(head != Fixture.manifest)
        let drift = Self.drift(to: head, paths: Fixture.paths + ["Tests/AsyncChannelTests/TestChannel.swift"])
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated == ["AsyncChannelTests": "target-missing"])
    }

    @Test("E91: a change to dependency statements alone gates nothing, as Package(dependencies:) does not",
          arguments: [
              ("from: \"1.7.0\"", "from: \"1.8.0\""),
              ("\"SWIFTCI_USE_LOCAL_DEPS\"", "\"SWIFTCI_LOCAL_DEPENDENCIES\""),
              ("== nil {", "== nil && ProcessInfo.processInfo.environment[\"CI\"] == nil {"),
              ("\"../swift-collections\"", "\"../../swift-collections\""),
              (
                  "  package.dependencies += [\n    .package(path: \"../swift-collections\")\n  ]",
                  "  package.dependencies.append(contentsOf: [\n    .package(path: \"../swift-collections\")\n  ])"
              ),
          ])
    func dependencyStatements(edit: (String, String)) {
        let head = Fixture.manifest.replacingOccurrences(of: edit.0, with: edit.1)
        #expect(head != Fixture.manifest)
        #expect(ManifestDigest(head).isStatic)
        let drift = Self.drift(to: head)
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated.isEmpty)
    }

    @Test("E91: a #if block or bare statement of dependency changes added at head gates nothing (swift-case-paths)",
          arguments: [
              "#if !os(Windows)\n  package.dependencies.append(\n"
                  + "    .package(url: \"https://github.com/apple/swift-docc-plugin\", from: \"1.0.0\")\n  )\n#endif",
              "package.dependencies = []",
              "if Context.environment[\"DOCS\"] != nil {\n#if os(macOS)\n"
                  + "  package.dependencies.append(.package(path: \"../docc\"))\n#endif\n} else if false {\n}",
          ])
    func dependencyBlockAdded(block: String) {
        let drift = Self.drift(to: Fixture.manifest + "\n" + block + "\n")
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated.isEmpty)
    }

    @Test("E91: other code outside Package(...) still gates, inside an environment-conditioned block or not",
          arguments: [
              // Settings every target inherits.
              Fixture.manifest.replacingOccurrences(of: "macOS 10.15", with: "macOS 11.0"),
              // A block that does more than change dependencies.
              Fixture.manifest.replacingOccurrences(
                  of: "  package.dependencies += [\n    .package(path:",
                  with: "  package.platforms = [.macOS(.v15)]\n  package.dependencies += [\n    .package(path:"
              ),
              // A function the manifest declares may do anything.
              Fixture.manifest.replacingOccurrences(
                  of: "  package.dependencies += [\n    .package(path: \"../swift-collections\")\n  ]",
                  with: "  package.dependencies += localDependencies()"
              ),
              // A closure, and the package named on the right-hand side.
              Fixture.manifest + "\npackage.dependencies += { [] }()\n",
              Fixture.manifest + "\npackage.dependencies += package.dependencies\n",
              // Another value's dependencies.
              Fixture.manifest + "\nAsyncAlgorithms_v1_0.dependencies += []\n",
          ])
    func outsideStillGates(head: String) {
        #expect(head != Fixture.manifest)
        let drift = Self.drift(to: head)
        #expect(drift.packageLevel == ["code outside Package(...)"])
        #expect(drift.packageLevelDetail == "package-level manifest difference (SW-9): code outside Package(...)")
    }

    @Test("E91: a dependency statement that uses code the manifest declares still gates, however it is spelled",
          arguments: DeclaredDependencyCases.all)
    func declaredCodeStillGates(_ example: DeclaredDependencyCases.Case) {
        let baseManifest = DeclaredDependencyCases.declaring(example.declarations, statement: example.base)
        let headManifest = DeclaredDependencyCases.declaring(example.declarations, statement: example.head)
        #expect(baseManifest != headManifest)
        #expect(ManifestDigest(baseManifest).isStatic)
        #expect(ManifestDigest(headManifest).isStatic)
        let drift = ManifestDrift(base: Fixture.side(baseManifest), head: Fixture.side(headManifest))
        #expect(drift.packageLevel == ["code outside Package(...)"])
    }

    @Test("E91: a stored constant the manifest declares is not its own code: switching between two gates nothing")
    func storedConstantsStayInert() {
        let declarations = "let remote: [Package.Dependency] = []\n"
            + "let local: [Package.Dependency] = [.package(path: \"../c\")]"
        let side = { (statement: String) in
            Fixture.side(DeclaredDependencyCases.declaring(declarations, statement: statement))
        }
        let drift = ManifestDrift(
            base: side("package.dependencies += remote"), head: side("package.dependencies += local")
        )
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.gated.isEmpty)
    }

    @Test("E91: targets read from a manifest that reads files are not comparable, changed or not")
    func readsFiles() throws {
        let reading = Fixture.manifest + "\nlet notes = try? String(contentsOf: URL(fileURLWithPath: \"NOTES\"))\n"
        let side = Fixture.side(reading)
        #expect(side.layout.targets != nil)
        for head in [reading, reading.replacingOccurrences(of: "from: \"1.7.0\"", with: "from: \"1.8.0\"")] {
            let drift = ManifestDrift(base: side, head: Fixture.side(head))
            #expect(drift.packageLevel == [ManifestDrift.readsFiles])
            let detail = try #require(drift.packageLevelDetail)
            #expect(detail == "manifest not comparable (SW-9): " + ManifestDrift.readsFiles)
            #expect(DenyList.violations(in: detail).isEmpty)
        }
    }

    @Test("E91: an environment-conditioned target append is not read; unchanged, the header says so once")
    func environmentAppend() throws {
        let side = Fixture.side(Fixture.appendsTarget)
        #expect(side.layout.targets == nil)
        let drift = ManifestDrift(base: side, head: side)
        #expect(drift.packageLevel.isEmpty)
        #expect(drift.unreadButUnchanged)
        let header = side.layout.disclosures + SwiftMatrixPipeline.manifestDisclosures(drift, swapped: [.r01, .r10])
        #expect(header.contains(SwiftPackageLayout.conventionFallbackDisclosure(for: "Package.swift")))
        #expect(header.contains(SwiftMatrixPipeline.unchangedManifestDisclosure))
        #expect(!header.contains(SwiftPackageLayout.staticManifestDisclosure(for: "Package.swift")))

        let changed = Fixture.appendsTarget.replacingOccurrences(of: "from: \"1.7.0\"", with: "from: \"1.8.0\"")
        let detail = try #require(ManifestDrift(base: side, head: Fixture.side(changed)).packageLevelDetail)
        #expect(detail == "package-level manifest difference (SW-9): " + ManifestDrift.changedDynamic)
    }
}
