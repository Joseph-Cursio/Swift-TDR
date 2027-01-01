import Foundation
import TDReviewCore
@testable import TDReviewSwiftProfile
import Testing

/// SW-1's note, §12.10: the pin a pure arm's workspace resolved reaches `td-review pr`'s report.
@Suite("swift-property-based disclosure in the pipeline report (SW-1, §12.10)")
struct PropertyBasedPipelineTests {
    private static let toolchain = "Apple Swift version 6.4.1 (swiftlang-6.4.1.0.1 clang-1700.0.0.1)"
    private static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Lib",
            targets: [.target(name: "Lib"), .testTarget(name: "LibTests", dependencies: ["Lib"])]
        )
        """
    private static let testPath = "Tests/LibTests/T.swift"
    private static let resolved = """
        {"originHash": "x", "pins": [
          {"identity": "swift-property-based", "kind": "remoteSourceControl",
           "location": "https://github.com/x-sheep/swift-property-based",
           "state": {"revision": "bb01", "version": "2.0.1"}}
        ], "version": 3}
        """

    /// A context whose head adds one test with `body`, in a workspace at `packageRoot`.
    private static func context(testBody body: String, packageRoot: String) -> ArmContext {
        let base = [testPath: "import Testing\n"]
        let head = [testPath: "import Testing\n@Test func t() async throws {\n    \(body)\n}\n"]
        let paths = ["Package.swift", "Sources/Lib/L.swift", testPath]
        let package = SwiftPackageSide(
            layout: SwiftPackageLayout.parse(manifest: manifest, paths: paths), manifest: manifest,
            manifestName: "Package.swift", paths: paths
        )
        func side(_ files: [String: String]) -> SwiftRevisionAnalysis.Side {
            let sources = files.keys.sorted().map { SourceFile(path: $0, contents: files[$0] ?? "") }
            return SwiftRevisionAnalysis.Side(
                snapshot: SwiftTestInventory.snapshot(of: sources), sources: sources, package: package
            )
        }
        let analysis = SwiftRevisionAnalysis(
            result: RevisionPairFixture.classify(base: base, head: head), base: side(base), head: side(head)
        )
        let request = MatrixRequest(
            repository: GitRepository(root: packageRoot),
            selection: RevisionSelection(base: "b", baseSelection: "given", head: "h", headSelection: "given"),
            packagePrefix: "", tier: .two, settings: ArmSettings(scratchRoot: packageRoot), toolVersion: "test"
        )
        return ArmContext(
            scratch: packageRoot, analysis: analysis, streamVersion: "6.4", toolchain: toolchain, request: request
        )
    }

    private static func workspace(_ revision: Revision, at root: String) -> SwiftWorkspace {
        SwiftWorkspace(
            production: revision, workspaceRoot: root, packageRoot: root, logDirectory: root,
            settings: ArmSettings(scratchRoot: root)
        )
    }

    private static func disclosures(_ context: ArmContext) -> [String] {
        SwiftMatrixPipeline.report(
            context.request, context: context, builder: MatrixBuilder(tier: .two, arms: []), rows: [],
            repeatedRows: 0
        ).disclosures
    }

    private static func temporaryDirectory() throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("td-review-pbt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }

    @Test("SW-1: a pure workspace's Package.resolved pin reaches the report when a row is randomised")
    func wiring() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        try Data(Self.resolved.utf8).write(to: URL(fileURLWithPath: FilePath.join(root, "Package.resolved")))
        let pin = PropertyBasedPin(version: "2.0.1", branch: nil, revision: "bb01")
        #expect(PropertyBasedPin.read(packageRoot: root) == pin)

        var context = Self.context(
            testBody: "try await propertyCheck(count: 5) { value in #expect(value >= 0) }", packageRoot: root
        )
        #expect(context.analysis.result.rows.contains { $0.flags.contains(.randomisedInputs) })
        context.adoptPureWorkspace(Self.workspace(.base, at: root))
        context.adoptPureWorkspace(Self.workspace(.head, at: root))
        #expect(context.propertyBasedPins == [.base: pin, .head: pin])
        #expect(context.workspaces.keys.sorted { $0.rawValue < $1.rawValue } == [.base, .head])

        let expected = try #require(PropertyBasedPin.disclosure(
            pins: [.base: pin, .head: pin], anyRandomised: true, toolchain: Self.toolchain
        ))
        #expect(expected.hasPrefix("swift-property-based 2.0.1 (base and head): "))
        #expect(Self.disclosures(context).filter { $0 == expected }.count == 1)
    }

    @Test("SW-1: no randomised row, or no pin in the workspace, leaves the line out")
    func omitted() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(atPath: root) }
        var unpinned = Self.context(
            testBody: "try await propertyCheck(count: 5) { value in #expect(value >= 0) }", packageRoot: root
        )
        unpinned.adoptPureWorkspace(Self.workspace(.head, at: root))
        #expect(unpinned.propertyBasedPins.isEmpty)
        #expect(!Self.disclosures(unpinned).contains { $0.hasPrefix(PropertyBasedPin.identity) })

        try Data(Self.resolved.utf8).write(to: URL(fileURLWithPath: FilePath.join(root, "Package.resolved")))
        var plain = Self.context(testBody: "#expect(Bool(true))", packageRoot: root)
        plain.adoptPureWorkspace(Self.workspace(.head, at: root))
        #expect(plain.propertyBasedPins[.head] != nil)
        #expect(!Self.disclosures(plain).contains { $0.hasPrefix(PropertyBasedPin.identity) })
    }
}
