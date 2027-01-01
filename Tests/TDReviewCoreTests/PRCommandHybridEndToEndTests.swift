import Foundation
import TDReviewCore
import Testing

/// EX-2–EX-4, EX-6, SW-8, SW-9, SW-11 on a real package: the hybrid arms. Builds both commits
/// and swaps test trees, so each test takes about a minute; runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr hybrid arms end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct PRCommandHybridEndToEndTests {
    static func manifest(tools: String = "6.0", extra: Bool = false) -> String {
        let extraTarget = extra ? "\n        .testTarget(name: \"ExtraTests\")," : ""
        return """
        // swift-tools-version: \(tools)
        import PackageDescription
        let package = Package(
            name: "Calc",
            products: [.library(name: "Calc", targets: ["Calc"])],
            targets: [
                .target(name: "Calc"),
                .target(name: "CalcSupport", dependencies: ["Calc"]),
                .testTarget(name: "CalcTests", dependencies: ["Calc", "CalcSupport"]),
                .testTarget(name: "CalcXCTests", dependencies: ["Calc"]),\(extraTarget)
            ]
        )
        """
    }

    static let baseCode = """
        public enum Calc {
            public static func add(_ a: Int, _ b: Int) -> Int { a + b }
            public static func half(_ a: Int) -> Int { a / 2 }
        }
        """

    /// Head rounds halves up and adds `double`.
    static let headCode = """
        public enum Calc {
            public static func add(_ a: Int, _ b: Int) -> Int { a + b }
            public static func half(_ a: Int) -> Int { (a + 1) / 2 }
            public static func double(_ a: Int) -> Int { a * 2 }
        }
        """

    static let usesHelper = """
        import Calc
        import CalcSupport
        import Testing

        @Test func usesHelper() { #expect(Calc.half(four()) == 2) }
        @Test func neighbour() { #expect(Calc.add(1, 1) == 2) }
        """

    static let xctests = """
        import Calc
        import XCTest

        final class CalcXCTests: XCTestCase {
            func testAdds() { XCTAssertEqual(Calc.add(1, 1), 2) }
        }
        """

    private static func base(_ fixture: GitFixture) throws -> String {
        try fixture.write("Package.swift", manifest())
        try fixture.write("Sources/Calc/Calc.swift", baseCode)
        try fixture.write("Sources/CalcSupport/Fixtures.swift", "public func four() -> Int { 4 }\n")
        try fixture.write("Tests/CalcTests/UsesHelper.swift", usesHelper)
        try fixture.write("Tests/CalcTests/Plain.swift", """
            import Calc
            import Testing

            @Test func plain() { #expect(Calc.half(4) == 2) }
            @Test func dropped() { #expect(Calc.half(8) == 4) }
            """)
        try fixture.write("Tests/CalcXCTests/CalcXCTests.swift", xctests)
        return try fixture.commit("base")
    }

    private static func rows(_ output: String) -> [String] {
        output.split(separator: "\n").map { $0.split(separator: " ").joined(separator: " ") }
    }

    @Test("A shared helper using a new API: DNC(unit) in R01, and the test beside it runs; a new test discriminates")
    func sharedHelperAndNewTest() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.base(fixture)
        let head = try Self.sharedHelperHead(fixture)

        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--all", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        let rows = Self.rows(run.stdout)
        let row = { (prefix: String) in rows.contains { $0.hasPrefix(prefix) } }
        #expect(run.stdout.hasPrefix("1 of 7 tests change outcome between old and new code (1 expected).\n"))
        #expect(row("expected CalcTests/halvesOddUp() new — FAIL@A — PASS N1 Demonstrates change"))
        // R01 D on a Support-affected row: no rule names it, so the row is Indeterminate (docs/rules.md).
        #expect(row("indeterminate CalcTests/usesHelper() support-affected PASS DNC PASS PASS R01 DNC(unit)"))
        // E145: the test beside it in the file is judged all the same.
        #expect(row("neutral CalcTests/neighbour() support-affected PASS PASS PASS PASS U1 Held"))
        #expect(row("note CalcTests/dropped() dropped PASS — PASS — X2 Redundant removal"))
        #expect(row("indeterminate ExtraTests/extra() new — HARNESS-INCOMPATIBLE"))
        #expect(run.stdout.contains("repair round 1 (whole build) excluded Sources/CalcSupport/Fixtures.swift"))
        #expect(run.stdout.contains("repair round 2 (CalcTests alone) left out CalcTests/usesHelper() (Tests/"))
        #expect(run.stdout.contains("    HARNESS-INCOMPATIBLE: ExtraTests (target-missing)"))
        #expect(run.stdout.contains("R11 ran the same selection"))
        // EX-2: the manifest change makes every row Support-affected, New or Dropped, so the
        // hybrids run the rows meaningful in them less the preassigned ones: R01 skips the
        // DNC row and extra() (6 − 2), and says so (E92); the two New rows are not meaningful
        // in R10, which runs the other 5.
        #expect(run.stdout.contains("R01 ran 4 of the 6 row(s) meaningful in it (EX-2); the other 2 were not run: "
            + "1 read DNC after repair (EX-4) and 1 read HARNESS-INCOMPATIBLE from a gated target (SW-9); "
            + "R11 ran the same selection"))
        #expect(run.stdout.contains("R10 ran 5 test(s), the rows meaningful in it (EX-2)"))
        #expect(!run.stdout.contains("td-review-arms/"))
    }

    @Test("SW-11: a target still failing at --repair-rounds is DNC(target), with the round limit as reason")
    func roundLimit() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.base(fixture)
        let head = try Self.sharedHelperHead(fixture)

        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path,
            "--base", base, "--head", head, "--repair-rounds", "1",
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(run.stdout.contains("    CalcTests: DNC(target) (round limit (1))"))
        #expect(!run.stdout.contains("repair round 2 (CalcTests alone)"))
        // NZ-1: CalcTests' four head rows share the R01 cell, so they are one group.
        #expect(Self.rows(run.stdout).contains {
            $0.hasPrefix("indeterminate CalcTests/halvesOddUp() +3 more new — DNC(target) — PASS ×4 R01 DNC(target)")
        })
        #expect(run.stdout.contains("R01 DNC(target): test target CalcTests not loaded: round limit (1) (EX-4)"))
        // EX-2: only CalcXCTests' row is left for R01 to run; E92 counts the rest.
        #expect(run.stdout.contains("R01 ran 1 of the "))
        #expect(!run.stdout.contains("R01 ran 1 test(s), the rows meaningful in it (EX-2)"))
    }

    /// The head of the shared-helper scenario: the helper uses a new API, a new test target
    /// appears, and Plain.swift gains a test that tells old code from new.
    private static func sharedHelperHead(_ fixture: GitFixture) throws -> String {
        try fixture.write("Package.swift", manifest(extra: true))
        try fixture.write("Sources/Calc/Calc.swift", headCode)
        let helper = "import Calc\npublic func four() -> Int { Calc.double(2) }\n"
        try fixture.write("Sources/CalcSupport/Fixtures.swift", helper)
        try fixture.write("Tests/CalcTests/Plain.swift", """
            import Calc
            import Testing

            @Test func plain() { #expect(Calc.half(4) == 2) }
            @Test func halvesOddUp() { #expect(Calc.half(3) == 2) }
            """)
        try fixture.write("Tests/ExtraTests/Extra.swift", "import Testing\n@Test func extra() {}\n")
        return try fixture.commit("head")
    }

    @Test("SW-9: a tools-version bump makes both hybrid arms HARNESS-INCOMPATIBLE, and the pure arms still run")
    func packageLevelDrift() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.base(fixture)
        try fixture.write("Package.swift", Self.manifest(tools: "6.1"))
        try fixture.write("Sources/Calc/Calc.swift", Self.headCode)
        try fixture.write("Tests/CalcTests/Later.swift", "import Testing\n@Test func later() {}\n")
        let head = try fixture.commit("head")

        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        let status = "harness-incompatible (package-level manifest difference (SW-9): tools version)"
        #expect(run.stdout.contains("  R01: \(status)"))
        #expect(run.stdout.contains("  R10: \(status)"))
        // NZ-1: every row whose R01 cell is HARNESS-INCOMPATIBLE for the same reason is one H1 group.
        let grouped = Self.rows(run.stdout).first { $0.contains("CalcTests/later()") } ?? ""
        #expect(grouped.hasPrefix("indeterminate CalcTests/later() +5 more new — HARNESS-INCOMPATIBLE"))
        #expect(grouped.contains("×6 R01 HARNESS-INCOMPATIBLE(package-level manifest difference (SW-9)"))
    }
    @Test("E86: an unchanged manifest that is not static still gets hybrid cells; a new test tells old code from new")
    func unchangedDynamicManifest() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        // swift-numerics' shape: a top-level constant used as exclude: makes the manifest not static.
        let dynamic = Self.manifest()
            .replacingOccurrences(of: "let package", with: "let excluded: [String] = []\nlet package")
            .replacingOccurrences(of: ".target(name: \"Calc\")", with: ".target(name: \"Calc\", exclude: excluded)")
        try fixture.write("Package.swift", dynamic)
        try fixture.write("Sources/Calc/Calc.swift", Self.baseCode)
        try fixture.write("Sources/CalcSupport/Fixtures.swift", "public func four() -> Int { 4 }\n")
        try fixture.write("Tests/CalcTests/UsesHelper.swift", Self.usesHelper)
        try fixture.write("Tests/CalcXCTests/CalcXCTests.swift", Self.xctests)
        let base = try fixture.commit("base")
        try fixture.write("Sources/Calc/Calc.swift", Self.headCode)
        try fixture.write("Tests/CalcTests/Odd.swift", """
            import Calc
            import Testing

            @Test func halvesOddUp() { #expect(Calc.half(3) == 2) }
            """)
        let head = try fixture.commit("head")

        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(run.stdout.contains("Package.swift is not static"))
        #expect(run.stdout.contains("the manifest is not static but is the same at both revisions"))
        // E92: no row is meaningful in R10 (production change, one New test), so only R01 swapped.
        #expect(run.stdout.contains("; R01 swaps the test roots found by SwiftPM convention"))
        #expect(run.stdout.contains("· R10 was skipped: "))
        #expect(!run.stdout.contains("package-level manifest difference"))
        #expect(Self.rows(run.stdout).contains {
            $0.hasPrefix("expected CalcTests/halvesOddUp() new — FAIL@A — PASS N1 Demonstrates change")
        })
    }

    @Test("E88: with no row meaningful in a hybrid, its tree is not swapped in or built")
    func emptySelectionSkipsSwap() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.base(fixture)
        let sameHalf = Self.headCode.replacingOccurrences(of: "(a + 1) / 2", with: "a / 2")
        try fixture.write("Sources/Calc/Calc.swift", sameHalf)
        let head = try fixture.commit("head")

        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(run.stdout.contains(
            "  R01: ran, 0 tests read (no row is meaningful in R01, so its test tree was not swapped in (EX-2))"
        ))
        #expect(run.stdout.contains(
            "  R10: ran, 0 tests read (no row is meaningful in R10, so its test tree was not swapped in (EX-2))"
        ))
        #expect(!run.stdout.contains("swapped in: "))
        #expect(!run.stdout.contains("repair round"))
        // E92: the provenance reads both hybrids as skipped, with no selection rerun.
        #expect(run.stdout.contains("· R01 was skipped: no row is meaningful in it, so its test tree was not "
            + "swapped in, no test ran in it and R11 ran no selection for it (EX-2, EX-6)"))
        #expect(run.stdout.contains("· R10 was skipped: "))
        #expect(!run.stdout.contains("ran the same selection"))
        #expect(!run.stdout.contains("selection run for"))
    }
}
