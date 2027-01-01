import Foundation
import TDReviewCore
import Testing

/// E100 through the real pipeline: a head whose production code does not compile, with no manifest
/// drift, so R10 is blocked by R11's failed build. Builds both commits, so it runs only with
/// `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr end to end: a head that does not build (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct HeadBuildFailureEndToEndTests {
    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Calc",
            platforms: [.macOS(.v14)],
            targets: [
                .target(name: "Calc"),
                .testTarget(name: "CalcTests", dependencies: ["Calc"]),
            ]
        )
        """

    static let tests = """
        import Calc
        import Testing

        @Suite struct CalcTests {
            @Test func adds() { #expect(Calc.add(2, 2) == 4) }
            @Test func halves() { #expect(Calc.half(4) == 2) }
        }
        """

    static let baseCode = """
        public enum Calc {
            public static func add(_ a: Int, _ b: Int) -> Int { a + b }
            public static func half(_ a: Int) -> Int { a / 2 }
        }
        """

    /// Line 3 returns a `String` where an `Int` is declared: the production target does not compile.
    static let headCode = """
        public enum Calc {
            public static func add(_ a: Int, _ b: Int) -> Int { a + b }
            public static func half(_ a: Int) -> Int { "half" }
        }
        """

    @Test("The text leads with the head line naming R10 and R11, the JSON has head_broken, the run exits 0")
    func headDoesNotBuild() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Sources/Calc/Calc.swift", Self.baseCode)
        try fixture.write("Tests/CalcTests/CalcTests.swift", Self.tests)
        let base = try fixture.commit("base")
        try fixture.write("Sources/Calc/Calc.swift", Self.headCode)
        let head = try fixture.commit("head")
        let arguments = ["pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head]

        let run = try CLIRun.tdReview(arguments)
        #expect(run.status == ExitStatus.completed.rawValue, "\(run.stderr)")
        let lines = run.stdout.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        #expect(lines.first == "Head build failed (R10, R11 build-failed): Sources/Calc/Calc.swift does not build; "
            + "no change of outcome is counted")
        #expect(lines.count > 1 && lines[1].hasPrefix("  Sources/Calc/Calc.swift:3:"), "\(run.stdout)")
        #expect(!run.stdout.contains("change outcome between old and new code"))
        #expect(run.stdout.contains("lead: head build failed, no change of outcome counted: hunk view first"))
        #expect(run.stdout.contains("×2 R11 DNC(target)"))
        #expect(run.stdout.contains("  R10: build-failed (R11 is build-failed, and R10 uses its workspace)"))
        #expect(DenyList.violations(in: run.stdout).isEmpty)

        let json = try CLIRun.tdReview(arguments + ["--format", "json"])
        #expect(json.status == ExitStatus.completed.rawValue, "\(json.stderr)")
        let document = try #require(
            try JSONSerialization.jsonObject(with: Data(json.stdout.utf8)) as? [String: Any]
        )
        #expect(document["schema_version"] as? String == "1.12")
        let headline = try #require(document["headline"] as? [String: Any])
        #expect(headline["head_broken"] as? String == "Sources/Calc/Calc.swift does not build")
        #expect(headline["changed"] == nil)
        #expect((document["lead"] as? [String: Any])?["head_broken"] as? Bool == true)
    }
}
