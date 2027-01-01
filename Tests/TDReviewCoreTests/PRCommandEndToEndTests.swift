import Foundation
import TDReviewCore
import Testing

/// EX-1, EX-5, EX-9, FI-10 on a real package: builds and runs both commits, so it takes about
/// a minute and runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct PRCommandEndToEndTests {
    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Calc",
            platforms: [.macOS(.v14)],
            targets: [
                .target(name: "Calc"),
                .testTarget(name: "CalcTests", dependencies: ["Calc"]),
                .testTarget(name: "CalcXCTests", dependencies: ["Calc"]),
            ]
        )
        """

    static let tests = """
        import Calc
        import Testing

        @Suite struct CalcTests {
            @Test func adds() { #expect(Calc.add(2, 2) == 4) }
            @Test func halves() { #expect(Calc.half(4) == 2) }
            @Test func risky() { #expect(Calc.risky(1) == 1) }
        }
        """

    static let xctests = """
        import Calc
        import XCTest

        final class CalcXCTests: XCTestCase {
            func testAdds() { XCTAssertEqual(Calc.add(1, 1), 2) }
            func testHalves() { XCTAssertEqual(Calc.half(2), 1) }
        }
        """

    static let baseCode = """
        public enum Calc {
            public static func add(_ a: Int, _ b: Int) -> Int { a + b }
            public static func half(_ a: Int) -> Int { a / 2 }
            public static func risky(_ a: Int) -> Int { a }
        }
        """

    static let headCode = """
        public enum Calc {
            public static func add(_ a: Int, _ b: Int) -> Int { a + b + 1 }
            public static func half(_ a: Int) -> Int { a / 2 }
            public static func risky(_ a: Int) -> Int {
                if a == 1 { fatalError("boom") }
                return a
            }
            public static func double(_ a: Int) -> Int { a * 2 }
        }
        """

    @Test("A regression, a trap and an XCTest regression flip; the trap is CRASH; the new test passes at head")
    func tierZero() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        try fixture.write("Package.swift", Self.manifest)
        try fixture.write("Sources/Calc/Calc.swift", Self.baseCode)
        try fixture.write("Tests/CalcTests/CalcTests.swift", Self.tests)
        try fixture.write("Tests/CalcXCTests/CalcXCTests.swift", Self.xctests)
        let base = try fixture.commit("base")
        try fixture.write("Sources/Calc/Calc.swift", Self.headCode)
        let added = "\n@Test func doubles() { #expect(Calc.double(2) == 4) }\n"
        try fixture.write("Tests/CalcTests/CalcTests.swift", Self.tests + added)
        let head = try fixture.commit("head")

        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        // RP-2: the headline comes first, k broken down by level (FI-10).
        #expect(run.stdout.hasPrefix("3 of 6 tests change outcome between old and new code (3 suspicious).\n"))
        #expect(run.stdout.contains("held: 2 (1 passed-or-skipped); whether they execute the change: unknown\n"))
        let rows = run.stdout.split(separator: "\n").map { $0.split(separator: " ").joined(separator: " ") }
        let row = { (prefix: String) in rows.contains { $0.hasPrefix(prefix) } }
        #expect(row("suspicious CalcTests.CalcTests/adds() unchanged PASS · · FAIL@A U2 Regression"))
        #expect(row("suspicious CalcTests.CalcTests/risky() unchanged PASS · · CRASH U2 Regression"))
        #expect(row("suspicious CalcXCTests.CalcXCTests/testAdds unchanged PASS · · FAIL@A U2 Regression"))
        // The new test calls an API only head has: in R01 its file does not compile (EX-4): N2.
        #expect(row("uninformative CalcTests/doubles() new — DNC — PASS N2 New API covered"))
        #expect(run.stdout.contains("[static]"))
        #expect(!run.stdout.contains(fixture.root.path))
        #expect(!run.stdout.contains("td-review-arms/"))
        #expect(!run.stdout.contains("R11: R11:"))
        // Every repeated row is run alone each time, so the crash takes no other row's repeat.
        #expect(run.stdout.contains("are run 3 times, each run alone in a fresh process (3 rows)"))
    }
}
