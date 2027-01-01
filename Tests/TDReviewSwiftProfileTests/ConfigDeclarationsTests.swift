import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// CF-1 in the Swift profile: declared test support (SW-10's override, OQ-2) and snapshot globs
/// (IN-6, CL-2), as the layout, the hybrid overlay and the classification read them (E59); and
/// configured pinned variables in every test process (EX-11, E61).
@Suite("CF-1: declared test support, snapshots and pinned variables in the Swift profile")
struct ConfigDeclarationsTests {
    static let manifest = """
        let package = Package(name: "App", products: [.library(name: "Lib", targets: ["Lib"])], targets: [
            .target(name: "Lib", dependencies: ["Fakes"]),
            .target(name: "Fakes"),
            .target(name: "Shared"),
            .testTarget(name: "LibTests", dependencies: ["Lib", "Fakes"]),
            .testTarget(name: "OtherTests", dependencies: ["Lib"]),
        ])
        """

    static func layout(_ declarations: ClassificationDeclarations, manifest: String? = manifest) -> SwiftPackageLayout {
        SwiftPackageLayout.parse(
            manifest: manifest,
            paths: [
                "Sources/Lib/L.swift", "Sources/Fakes/F.swift", "Tests/LibTests/T.swift", "Tests/OtherTests/O.swift",
            ],
            declarations: declarations
        )
    }

    @Test("A declared target is test support though production uses it, with the test targets that reach it")
    func declaredSupport() throws {
        // Lib depends on Fakes, so SW-10 alone keeps Fakes production.
        #expect(Self.layout(.empty).classify("Sources/Fakes/F.swift").pathClass == .production)
        let layout = Self.layout(ClassificationDeclarations(testSupport: ["Fakes"]))
        #expect(layout.classify("Sources/Fakes/F.swift") == SwiftPathClassification(
            pathClass: .testSupport, module: "Fakes", dependentTestModules: ["LibTests"]
        ))
        #expect(layout.disclosures.contains("test support declared in .td-review.yml (CF-1): Fakes"))
    }

    @Test("A declared target no test target reaches marks every test target (CL-2 over-approximates)")
    func unreachedSupport() {
        let layout = Self.layout(ClassificationDeclarations(testSupport: ["Shared"]))
        #expect(layout.classify("Sources/Shared/S.swift").dependentTestModules == ["LibTests", "OtherTests"])
    }

    @Test("A name the manifest does not declare, or a test target, is disclosed and ignored")
    func badNames() {
        let layout = Self.layout(ClassificationDeclarations(testSupport: ["Gone", "LibTests"]))
        #expect(layout.disclosures.contains("test_support names Gone, which the manifest does not declare (CF-1)"))
        #expect(layout.disclosures.contains(
            "test_support names LibTests, declared .testTarget; only a .target or .systemLibrary can be test support "
                + "(CF-1)"
        ))
        #expect(layout.classify("Tests/LibTests/T.swift").pathClass == .test)
        #expect(!layout.disclosures.contains { $0.hasPrefix("test support declared") })
    }

    @Test("Under the convention layout a declared target is Sources/<Name>/ and marks every test target")
    func conventionSupport() {
        let layout = Self.layout(ClassificationDeclarations(testSupport: ["Fakes"]), manifest: "let x = dynamic()")
        #expect(layout.targets == nil)
        #expect(layout.classify("Sources/Fakes/F.swift") == SwiftPathClassification(
            pathClass: .testSupport, module: "Fakes", dependentTestModules: ["LibTests", "OtherTests"]
        ))
        #expect(layout.classify("Sources/Lib/L.swift").pathClass == .production)
        // E99: a declared support target keeps every file test-support, one SwiftPM would not build too.
        #expect(layout.classify("Sources/Fakes/data.json") == SwiftPathClassification(
            pathClass: .testSupport, module: "Fakes", dependentTestModules: ["LibTests", "OtherTests"]
        ))
        #expect(layout.classify("Sources/Lib/data.json").pathClass == .other)
        #expect(layout.disclosures.last
            == "test support declared in .td-review.yml (CF-1): Fakes; by convention, so each marks every test target")
    }

    @Test("A declared snapshot outside the test tree marks every test target; Swift and test paths keep their class")
    func snapshots() {
        let declarations = ClassificationDeclarations(snapshots: [GlobPattern("**/__Snapshots__/**")])
        // Under the convention (`manifest: nil`), Sources/Lib/__Snapshots__/view.png reads other first
        // (E99), and the declared glob still makes it resource/snapshot.
        for layout in [Self.layout(declarations), Self.layout(declarations, manifest: nil)] {
            #expect(layout.classify("Snapshots/__Snapshots__/view.png") == SwiftPathClassification(
                pathClass: .resourceOrSnapshot, dependentTestModules: ["LibTests", "OtherTests"]
            ))
            #expect(layout.classify("Sources/Lib/__Snapshots__/view.png").pathClass == .resourceOrSnapshot)
            #expect(layout.classify("Sources/Lib/__Snapshots__/Recorder.swift").pathClass == .production)
            #expect(layout.classify("Tests/LibTests/__Snapshots__/a.png")
                == SwiftPathClassification(pathClass: .resourceOrSnapshot, module: "LibTests"))
            #expect(layout.classify("Package.swift").pathClass == .manifest)
        }
        let support = Self.layout(ClassificationDeclarations(
            testSupport: ["Fakes"], snapshots: [GlobPattern("Sources/Fakes/**")]
        ))
        #expect(support.classify("Sources/Fakes/data.json").pathClass == .testSupport)
    }

    @Test("The hybrid overlay swaps declared snapshots outside the test tree, and a declared support target")
    func overlay() {
        let paths = [
            "Package.swift", "Sources/Lib/L.swift", "Sources/Fakes/F.swift", "Tests/LibTests/T.swift",
            "Tests/OtherTests/O.swift", "Snapshots/a.png", "Snapshots/Recorder.swift",
        ]
        let declarations = ClassificationDeclarations(testSupport: ["Fakes"], snapshots: [GlobPattern("Snapshots/**")])
        let side = SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: Self.manifest, paths: paths, declarations: declarations),
            manifest: Self.manifest, manifestName: "Package.swift", paths: paths
        )
        let plan = OverlayPlan(production: side, tests: side, gated: [:])
        #expect(plan.loosePaths == ["Snapshots/a.png"])
        #expect(plan.swapRoots.contains("Sources/Fakes"))
        let plain = SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: Self.manifest, paths: paths), manifest: Self.manifest,
            manifestName: "Package.swift", paths: paths
        )
        #expect(OverlayPlan(production: plain, tests: plain, gated: [:]).loosePaths.isEmpty)
    }

    @Test("Under the convention layout, the hybrid swaps a declared support target from the source dir it is in")
    func conventionPackageTargets() {
        let paths = ["Package.swift", "Source/Fakes/F.swift", "Source/Lib/L.swift", "Tests/LibTests/T.swift"]
        let side = SwiftPackageSide(
            layout: SwiftPackageLayout.parse(
                manifest: "let x = dynamic()", paths: paths,
                declarations: ClassificationDeclarations(testSupport: ["Fakes", "Absent"])
            ),
            manifest: "let x = dynamic()", manifestName: "Package.swift", paths: paths
        )
        let targets = PackageTargets(side)
        #expect(targets.support["Fakes"]?.root == "Source/Fakes")
        #expect(targets.support["Fakes"]?.kind == .testSupport)
        #expect(targets.support["Absent"] == nil)
        #expect(OverlayPlan(production: side, tests: side, gated: [:]).swapRoots.contains("Source/Fakes"))
    }

    @Test("td-review pr's pipeline hands the declarations to the classification and the list to the findings")
    func pipelineWiring() throws {
        let fixture = try PackageRepositoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Sources/Lib/L.swift", "public func f() {}\n")
        try fixture.write("Tests/LibTests/T.swift", "import Testing\n@Test func t() {}\n")
        try fixture.write("Snapshots/a.png", "1")
        try fixture.git("add", "-A")
        try fixture.git("commit", "--quiet", "-m", "base")
        let base = try fixture.git("rev-parse", "HEAD")
        try fixture.write("Snapshots/a.png", "2")
        try fixture.git("commit", "--quiet", "-am", "head")
        let head = try fixture.git("rev-parse", "HEAD")
        let config = TDReviewConfig(snapshots: [GlobPattern("Snapshots/**")], knownFlaky: ["LibTests/t()"])
        var request = MatrixRequest(
            repository: fixture.repository,
            selection: RevisionSelection(base: base, baseSelection: "given", head: head, headSelection: "given"),
            packagePrefix: "", tier: .two, settings: ArmSettings(scratchRoot: "/tmp"), toolVersion: "test"
        )
        request.config = ResolvedConfig(
            commandLine: .init(), config: config, file: .explicit(path: "c.yml")
        )
        let analysis = try SwiftMatrixPipeline.analysis(request)
        #expect(analysis.result.changedPaths.first { $0.path == "Snapshots/a.png" }?.pathClass == .resourceOrSnapshot)
        let report = MatrixReport(
            header: ClassificationHeader(
                base: base, baseSelection: "given", head: head, headSelection: "given", packagePath: "",
                toolVersion: "test", profile: nil, profileVersion: nil
            ),
            tier: .two, headline: MatrixHeadline(baseBroken: nil, changed: 0, total: 0, held: 0), rows: [], arms: [],
            repetition: RepetitionProtocol(runs: 3, repeatedRows: 0), controls: [], changedPaths: [], disclosures: [],
            warnings: []
        )
        let context = SwiftMatrixPipeline.findingsContext(
            report, request: request, analysis: analysis, linkage: .notBuilt("x"), baseBroken: nil
        )
        #expect(context.knownFlaky == ["LibTests/t()"])
        #expect(context.headTestModules == ["LibTests", "OtherTests"])
    }

    @Test("Configured variables reach every test process, the fingerprint and the disclosed controls (E61)")
    func pinned() throws {
        let configured = ["FEATURE": "on"]
        let environment = SwiftDeterminismControls.testEnvironment(home: "/h", temporary: "/t", configured: configured)
        #expect(environment["FEATURE"] == "on")
        #expect(environment["TZ"] == "UTC")
        #expect(environment["HOME"] == "/h")
        let fingerprint = SwiftToolchain.fingerprint(
            versionLine: "Swift 6.4", channels: [], locale: .notConfigured, configured: configured
        )
        #expect(fingerprint["pinned"]?.contains("FEATURE=on") == true)
        #expect(fingerprint["pinned"]?.contains("TZ=UTC") == true)
        let controls = SwiftDeterminismControls.controls(configured: configured)
        #expect(controls.count == SwiftDeterminismControls.controls.count + 1)
        #expect(controls.last?.setting == "FEATURE=on")
        #expect(SwiftDeterminismControls.controls(configured: [:]) == SwiftDeterminismControls.controls)
        for name in ["TZ", "HOME", "PATH", "TMPDIR", "SWIFT_DETERMINISTIC_HASHING"] {
            #expect(throws: ConfigError.self) {
                let config = TDReviewConfig(pinned: [name: "x"])
                try SwiftDeterminismControls.checkConfigured(config, origin: ".td-review.yml")
            }
        }
        try SwiftDeterminismControls.checkConfigured(TDReviewConfig(pinned: configured), origin: ".td-review.yml")
    }

    @Test("A reserved variable's error names the line of the first one in the file (E57, E61)", arguments: [
        ("pinned:\n  FEATURE: x\n  TZ: Europe/Paris\n", "TZ", 3),
        ("tier: 1\npinned:\n  TZ: Europe/Paris\n  HOME: /h\n", "TZ", 3),
        ("pinned: {HOME: /h, TZ: Europe/Paris}\n", "HOME", 1),
    ])
    func reservedLine(_ text: String, _ name: String, _ line: Int) throws {
        let config = try TDReviewConfig.parse(text, origin: ".td-review.yml")
        let error = try #require(throws: ConfigError.self) {
            try SwiftDeterminismControls.checkConfigured(config, origin: ".td-review.yml")
        }
        #expect(error.line == line)
        #expect(error.message.hasPrefix("`pinned` cannot set \(name): "))
        #expect(error.description.hasPrefix(".td-review.yml, line \(line): "))
    }
}
