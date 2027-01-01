import Foundation
import TDReviewCore
import Testing

/// D26 on a real package whose lone targets keep their files directly in `Sources/` and `Tests/`. `classify` builds
/// nothing; the `td-review pr` runs build both commits and swap the whole of `Tests/`, so they need `TD_REVIEW_E2E=1`.
@Suite("D26: a package with its files directly in Sources/ and Tests/", .serialized)
struct WholeDirectoryEndToEndTests {
    /// `dynamic`: the manifest is not static, so its targets come from the fallback (D25).
    private static func manifest(dynamic: Bool) -> String {
        """
        // swift-tools-version: 5.9
        import PackageDescription
        let used: [Target.Dependency] = ["Calc"]
        let package = Package(
            name: "Calc",
            products: [.library(name: "Calc", targets: ["Calc"])],
            targets: [
                .target(name: "Calc"),
                .testTarget(name: "CalcTests", dependencies: \(dynamic ? "used" : "[\"Calc\"]")),
            ]
        )
        """
    }

    /// The head rounds halves up; one test is new, and an XCTest file sits in a folder of its own.
    private static func commits(_ fixture: GitFixture, dynamic: Bool) throws -> (base: String, head: String) {
        let code = { (half: String) in
            "public enum Calc {\n    public static func half(_ a: Int) -> Int { \(half) }\n}\n"
        }
        let tests = """
            import Calc
            import Testing

            @Test func evenHalf() { #expect(Calc.half(4) == 2) }

            """
        try fixture.write("Package.swift", manifest(dynamic: dynamic))
        try fixture.write("Sources/Calc.swift", code("a / 2"))
        try fixture.write("Tests/HalfTests.swift", tests)
        try fixture.write("Tests/Older/OlderTests.swift", """
            import Calc
            import XCTest

            final class OlderTests: XCTestCase {
                func testZero() { XCTAssertEqual(Calc.half(0), 0) }
            }
            """)
        let base = try fixture.commit("base")
        try fixture.write("Sources/Calc.swift", code("(a + 1) / 2"))
        let added = "@Test func oddHalfRoundsUp() { #expect(Calc.half(3) == 2) }\n"
        try fixture.write("Tests/HalfTests.swift", tests + added)
        return (base, try fixture.commit("head"))
    }

    @Test("classify reads the tests and the production file", arguments: [false, true])
    func classify(dynamic: Bool) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let (base, head) = try Self.commits(fixture, dynamic: dynamic)
        let run = try CLIRun.tdReview([
            "classify", "--package-path", fixture.root.path, "--base", base, "--head", head, "--all",
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(run.stdout.contains("Tests: 3 ("))
        #expect(run.stdout.contains("CalcTests/oddHalfRoundsUp()"))
        #expect(run.stdout.contains("CalcTests.OlderTests/testZero"))
        let lines = run.stdout.split(separator: "\n").map { $0.split(separator: " ").joined(separator: " ") }
        #expect(lines.contains("production modified Sources/Calc.swift"))
        #expect(lines.contains("test modified Tests/HalfTests.swift"))
    }

    @Test("classify counts a submodule at Tests/CalcTests: files beside it are no target's", arguments: [false, true])
    func submodule(dynamic: Bool) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let (_, head) = try Self.commits(fixture, dynamic: dynamic)
        try FileManager.default.createDirectory(
            at: fixture.root.appendingPathComponent("Tests/CalcTests"), withIntermediateDirectories: true
        )
        try fixture.git("update-index", "--add", "--cacheinfo", "160000,\(head),Tests/CalcTests")
        try fixture.git("commit", "-q", "-m", "add the submodule")
        let base = try fixture.git("rev-parse", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines)
        try fixture.write("Tests/HalfTests.swift", "import Testing\n@Test func edited() {}\n")
        try fixture.git("commit", "-q", "-m", "edit a test", "Tests/HalfTests.swift")
        let edited = try fixture.git("rev-parse", "HEAD").trimmingCharacters(in: .whitespacesAndNewlines)
        let run = try CLIRun.tdReview([
            "classify", "--package-path", fixture.root.path, "--base", base, "--head", edited, "--all",
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        let lines = run.stdout.split(separator: "\n").map { $0.split(separator: " ").joined(separator: " ") }
        #expect(lines.contains("other modified Tests/HalfTests.swift"))
        #expect(lines.contains { $0.hasPrefix("Tests: 0") })
    }

    @Test(
        "td-review pr runs every arm: the new test fails on the old code, and R01 swaps the whole of Tests/",
        .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
        arguments: [false, true]
    )
    func pullRequest(dynamic: Bool) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let (base, head) = try Self.commits(fixture, dynamic: dynamic)
        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        let rows = run.stdout.split(separator: "\n").map { $0.split(separator: " ").joined(separator: " ") }
        #expect(run.stdout.hasPrefix("1 of 3 tests change outcome between old and new code (1 expected).\n"))
        #expect(rows.contains { $0.contains("CalcTests/oddHalfRoundsUp() new — FAIL@A — PASS N1") })
        #expect(!run.stdout.contains("HARNESS-INCOMPATIBLE"))
        #expect(!run.stdout.contains("no inventory entry"))
    }

    @Test(
        "td-review pr runs the hybrids when the head moves the tests into Tests/CalcTests (D26, SW-8)",
        .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
        arguments: [false, true]
    )
    func movedTests(dynamic: Bool) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let (base, _) = try Self.commits(fixture, dynamic: dynamic)
        for path in ["HalfTests.swift", "Older"] {
            try FileManager.default.createDirectory(
                at: fixture.root.appendingPathComponent("Tests/CalcTests"), withIntermediateDirectories: true
            )
            try fixture.git("mv", "Tests/\(path)", "Tests/CalcTests/\(path)")
        }
        let head = try fixture.commit("move the tests")
        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(run.stdout.hasPrefix("1 of 3 tests change outcome between old and new code (1 expected).\n"))
        #expect(run.stdout.contains("tests swapped in: Tests\n"))
        #expect(!run.stdout.contains("HARNESS-INCOMPATIBLE"))
        #expect(!run.stdout.contains("no inventory entry"))
    }
}
