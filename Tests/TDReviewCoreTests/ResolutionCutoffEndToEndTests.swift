import Foundation
import TDReviewCore
import Testing

/// EX-10, SW-9 on a real package: a revision with no committed `Package.resolved` resolves its
/// file:// dependency under `--resolution-cutoff`. Builds and runs three arms, so it runs only
/// with `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr resolution cutoff end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct ResolutionCutoffEndToEndTests {
    static let dependencyManifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Dep",
            products: [.library(name: "Dep", targets: ["Dep"])],
            targets: [.target(name: "Dep")]
        )
        """

    /// SwiftPM's identity for a file:// dependency: its directory name, lowercased.
    static func identity(_ dependency: String) -> String {
        URL(fileURLWithPath: dependency).lastPathComponent.lowercased()
    }

    static func manifest(dependency: String) -> String {
        """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "App",
            platforms: [.macOS(.v14)],
            dependencies: [.package(url: "file://\(dependency)", from: "1.0.0")],
            targets: [
                .target(name: "App", dependencies: [.product(name: "Dep", package: "\(identity(dependency))")]),
                .testTarget(name: "AppTests", dependencies: ["App"]),
            ]
        )
        """
    }

    static let code = """
        import Dep
        public enum App {
            public static var depVersion: String { Dep.version }
        }
        """

    static let tests = """
        import App
        import Testing

        @Test func usesTheDependency() { #expect(!App.depVersion.isEmpty) }
        @Test func resolvedBeforeTheCutoff() { #expect(App.depVersion == "1.0.0") }
        """

    @Test("A revision with no Package.resolved takes the tag dated before the cutoff, in the pure and hybrid arms")
    func cutoffPinsTheOlderTag() throws {
        let dependency = try GitFixture()
        defer { dependency.remove() }
        try dependency.write("Package.swift", Self.dependencyManifest)
        try dependency.write("Sources/Dep/Dep.swift", "public let version = \"1.0.0\"\n")
        try dependency.commit("1.0.0", date: "2025-01-01T12:00:00Z")
        try dependency.git("tag", "1.0.0")
        try dependency.write("Sources/Dep/Dep.swift", "public let version = \"1.1.0\"\n")
        try dependency.commit("1.1.0", date: "2025-06-01T12:00:00Z")
        try dependency.git("tag", "1.1.0")

        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Self.manifest(dependency: dependency.resolvedRoot))
        try fixture.write("Sources/App/App.swift", Self.code)
        try fixture.write("Tests/AppTests/AppTests.swift", Self.tests)
        let base = try fixture.commit("base")
        let added = "\n@Test func newAtHead() { #expect(App.depVersion.hasPrefix(\"1.0\")) }\n"
        try fixture.write("Tests/AppTests/AppTests.swift", Self.tests + added)
        let head = try fixture.commit("head")

        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head,
            "--resolution-cutoff", "2025-03-14", "--format", "json",
        ])
        #expect(run.status == ExitStatus.completed.rawValue, "\(run.stderr)")
        let json = try #require(try JSONSerialization.jsonObject(with: Data(run.stdout.utf8)) as? [String: Any])
        let header = try #require(json["header"] as? [String: Any])
        let disclosures = header["disclosures"] as? [String] ?? []
        for revision in ["base", "head"] {
            #expect(disclosures.contains("\(revision) resolved: cutoff 2025-03-14 (no Package.resolved)"))
            let identity = Self.identity(dependency.resolvedRoot)
            let pins = "\(revision) pins under the cutoff: \(identity) 1.0.0 (EX-10)"
            #expect(disclosures.contains(pins), "\(disclosures)")
        }
        #expect(!disclosures.contains { $0.contains("could not be met") })
        let arms = header["arms"] as? [[String: Any]] ?? []
        #expect(arms.count == 4)
        #expect(arms.allSatisfy { $0["resolution_cutoff"] as? String == "2025-03-14" }, "\(arms)")

        // 1.1.0 is newer than the cutoff: every arm that ran the test saw 1.0.0 (R01 builds in base's
        // workspace and inherits its pins, SW-9).
        let document = try PRDocument(run.stdout)
        let pinned = try document.row("resolvedBeforeTheCutoff()")
        #expect(pinned.cell("R00") == "PASS", "\(pinned)")
        #expect(pinned.cell("R11") == "PASS", "\(pinned)")
        let new = try document.row("newAtHead()")
        #expect(new.cell("R01") == "PASS", "\(new)")
        #expect(new.cell("R11") == "PASS", "\(new)")
    }
}
