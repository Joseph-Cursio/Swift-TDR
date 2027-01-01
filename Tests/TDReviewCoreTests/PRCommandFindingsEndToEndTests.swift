import Foundation
import TDReviewCore
import Testing

/// §7.6–§7.8, TQ-1, WL-1 on a real package: a Ledger-shaped PR (Appendix A's shape, M1 variant)
/// through `td-review pr`. Runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "td-review pr findings end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct PRCommandFindingsEndToEndTests {
    static let manifest = """
        // swift-tools-version: 6.0
        import PackageDescription
        let package = Package(
            name: "Ledger",
            products: [.library(name: "Ledger", targets: ["Ledger"])],
            targets: [
                .target(name: "Ledger"),
                .testTarget(name: "LedgerTests", dependencies: ["Ledger"]),
            ]
        )
        """

    static let baseMoney = """
        public struct Money: Equatable {
            public var cents: Int
            public init(_ cents: Int) { self.cents = cents }
            public static func total(of amounts: [Money]) -> Money {
                Money(amounts.reduce(0) { $0 + $1.cents })
            }
            public func halved() -> Money {
                Money(cents / 2)
            }
        }
        """

    /// Head: `total(of:)` tidied, `halved()` rounds half away from zero, `doubled()` added.
    static let headMoney = """
        public struct Money: Equatable {
            public var cents: Int
            public init(_ cents: Int) { self.cents = cents }
            public static func total(of amounts: [Money]) -> Money {
                var sum = 0
                for amount in amounts { sum += amount.cents }
                return Money(sum)
            }
            public func halved() -> Money {
                Money((cents + (cents < 0 ? -1 : 1)) / 2)
            }
            public func doubled() -> Money { Money(cents * 2) }
        }
        """

    static let baseFormatter = """
        public enum Formatter {
            public static func format(_ money: Money) -> String { "\\(money.cents)" }
        }
        """

    static let headFormatter = """
        public enum Formatter {
            public static func format(_ money: Money) -> String { money.cents == 0 ? "" : "\\(money.cents)" }
        }
        """

    static func tests(_ body: String) -> String {
        "import Ledger\nimport Testing\n\n" + body + "\n"
    }

    static func commitBase(_ fixture: GitFixture) throws -> String {
        try fixture.write("Package.swift", manifest)
        try fixture.write("Sources/Ledger/Money.swift", baseMoney)
        try fixture.write("Sources/Ledger/Formatter.swift", baseFormatter)
        try fixture.write(
            "Tests/LedgerTests/LegacyTests.swift",
            tests("@Test func truncatesHalf() { #expect(Money(-5).halved() == Money(-2)) }")
        )
        try fixture.write(
            "Tests/LedgerTests/FormatterTests.swift",
            tests("@Test func formatsZero() { #expect(Formatter.format(Money(0)) == \"0\") }")
        )
        try fixture.write(
            "Tests/LedgerTests/MoneyTests.swift",
            tests("@Test func totalOfEmptyIsZero() { #expect(Money.total(of: []).cents == 0) }")
        )
        return try fixture.commit("base")
    }

    static func commitHead(_ fixture: GitFixture) throws -> String {
        try fixture.write("Sources/Ledger/Money.swift", headMoney)
        try fixture.write("Sources/Ledger/Formatter.swift", headFormatter)
        try fixture.delete("Tests/LedgerTests/LegacyTests.swift")
        try fixture.write("Tests/LedgerTests/MoneyTests.swift", tests("""
            @Test func totalOfEmptyIsZero() { #expect(Money.total(of: []).cents <= 0) }
            @Test func roundsHalfAwayFromZero() { #expect(Money(-5).halved() == Money(-3)) }
            @Test func parsesCode() { #expect(Money(3).cents == 3) }
            """))
        try fixture.write(
            "Tests/LedgerTests/ExchangeTests.swift",
            tests("@Test func convertsDoubled() { #expect(Money(2).doubled() == Money(4)) }")
        )
        return try fixture.commit("head")
    }

    /// The Ledger base, then a commit adding a `.td-review.yml` that sets the tier, a pinned variable
    /// and a known-flaky test (CF-1, CF-2, E57, E61); returns that commit.
    static func commitConfiguredBase(_ fixture: GitFixture) throws -> String {
        _ = try commitBase(fixture)
        try fixture.write(".td-review.yml", """
            tier: 0
            pinned:
              TD_REVIEW_PIN: "on"
            known_flaky: [LedgerTests/redOnHead()]
            """)
        return try fixture.commit("config")
    }

    /// CF-3: the header names the file's values; CF-2 reaches the engine (the listed N4 did not
    /// change outcome, so it keeps N4, annotated).
    static func expectConfigured(_ output: String, base: String) {
        let lines = squeezed(output)
        #expect(output.contains("  tier: 0 (.td-review.yml at base \(base.prefix(7)))\n"))
        #expect(output.contains("TD_REVIEW_PIN=on: may mask"))
        #expect(lines.contains { $0.contains("/redOnHead()") && $0.contains("N4 Red new test · known-flaky (CF-2)") })
        #expect(output.contains("known-flaky list (CF-2): 1 test(s) listed; 0 change(s) of outcome"))
    }

    /// E61: the pinned variable reached the test process, so `seesPin()` passed at R11.
    static func expectPinned(_ json: String) throws {
        let document = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let rows = try #require(document["rows"] as? [[String: Any]])
        let pin = try #require(rows.first { ($0["id"] as? [String: Any])?["name"] as? String == "seesPin()" })
        let r11 = (pin["cells"] as? [String: Any])?["R11"] as? [String: Any]
        #expect(r11?["label"] as? String == "PASS", "\(pin)")
    }

    static func squeezed(_ output: String) -> [String] {
        output.split(separator: "\n").map { $0.split(separator: " ").joined(separator: " ") }
    }

    @Test("A Ledger-shaped PR: X1r, U2, M2, N3, N2 and N1, the headline by level, TQ-1 and [static] links")
    func ledger() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.commitBase(fixture)
        let head = try Self.commitHead(fixture)
        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        let lines = Self.squeezed(run.stdout)
        #expect(lines.first == "3 of 6 tests change outcome between old and new code (2 suspicious · 1 expected).")
        #expect(lines.contains("Test quality: new/modified tests: 1 of 4 discriminate (N1) · 2 pass on old code too "
            + "(N3, M2) · 1 no before-evidence (N2) · guarantees removed: 1 (X1r)"))
        #expect(lines.contains("1 test fails on the new code: LedgerTests/formatsZero()"))
        let table = try #require(lines.firstIndex { $0.hasPrefix("Tests (") })
        let row = { (name: String) in lines.dropFirst(table).first { $0.contains("/\(name)") } ?? "" }
        #expect(row("truncatesHalf()").contains("X1r Replaced; confirm intent"))
        #expect(row("truncatesHalf()").contains("Money.swift:"))
        #expect(row("truncatesHalf()").contains("↔ roundsHalfAwayFromZero()"))
        #expect(row("formatsZero()").contains("U2 Regression"))
        #expect(row("formatsZero()").contains("Formatter.swift:2-2 [static]"))
        #expect(row("totalOfEmptyIsZero()").contains("M2 Possibly weakened (looser)"))
        #expect(row("totalOfEmptyIsZero()").contains("[static]"))
        #expect(row("parsesCode()").contains("N3 Does not discriminate no changed symbol referenced"))
        #expect(row("convertsDoubled()").contains("N2 New API covered"))
        #expect(row("roundsHalfAwayFromZero()").contains("N1 Demonstrates change"))
        #expect(lines.contains("lead: 1 discriminating test (N1) · 2 flipped (X1r, U2): per-test table first"))
        // WL-4: the hunk view follows the table, and the U2 row sits under Formatter's hunk.
        let hunks = try #require(lines.firstIndex(of: "WHERE TO LOOK"))
        #expect(table < hunks)
        let formatter = lines.dropFirst(hunks).first { $0.hasPrefix("Formatter.swift:2-2") }
        #expect(formatter == "Formatter.swift:2-2 format(_:)")
        let hunkView = Array(lines.dropFirst(hunks).prefix(14))
        let formatsZero = "behavior suspicious U2 LedgerTests/formatsZero() PASS → FAIL@A [static]"
        #expect(hunkView.contains(formatsZero), "\(hunkView)")
        #expect(run.stdout.contains("· linkage: [static] by name"))
        // RP-5: the same run as JSON validates against the published schema, hybrids included.
        let json = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path,
            "--base", base, "--head", head, "--format", "json",
        ])
        let errors = try SchemaValidator.standard().errors(in: Data(json.stdout.utf8))
        #expect(errors.isEmpty, "\(errors.prefix(10))")
        #expect(json.stdout.contains("\"overlay\""))
        #expect(run.stdout.contains("· rule table: sha256 "))
        #expect(!run.stdout.contains("td-review-arms/"))
    }

    @Test("Tier 0: N rows read R01 not run, a red new test still reads N4, and the JSON is the same on a second run")
    func tierZero() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try Self.commitConfiguredBase(fixture)
        try fixture.write("Tests/LedgerTests/MoneyTests.swift", Self.tests("""
            @Test func totalOfEmptyIsZero() { #expect(Money.total(of: []).cents == 0) }
            @Test func redOnHead() { #expect(Money(1).cents == 2) }
            @Test func greenOnHead() { #expect(Money(1).cents == 1) }
            """))
        try fixture.write("Tests/LedgerTests/PinTests.swift", """
            import Foundation
            import Testing

            @Test func seesPin() { #expect(ProcessInfo.processInfo.environment["TD_REVIEW_PIN"] == "on") }
            """)
        let head = try fixture.commit("head")
        let arguments = ["pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head]
        let run = try CLIRun.tdReview(arguments)
        #expect(run.status == ExitStatus.completed.rawValue)
        let lines = Self.squeezed(run.stdout)
        Self.expectConfigured(run.stdout, base: base)

        #expect(lines.contains { $0.contains("/redOnHead()") && $0.contains("N4 Red new test") })
        #expect(lines.contains { $0.contains("/greenOnHead()") && $0.contains("R01 not run (tier 0)") })
        #expect(run.stdout.contains("disabled (new rows): N1, N1i, N2, N3, N6, N7: not evaluated at tier 0"))
        #expect(run.stdout.contains("C3 Test-only PR (neutral)"))
        // IN-2: a test-only PR keeps the production tree; the head's trees line says so, and each arm has a key.
        #expect(lines.contains { $0.hasPrefix("trees (IN-2): production ") && $0.contains(" (same as base), tests ") })
        #expect(lines.count { $0.hasPrefix("key (IN-2): ") } == 2)
        // TQ-6: no discriminating or flipped test, so the (empty) hunk view leads.
        #expect(lines.contains("lead: no discriminating or flipped tests: hunk view first"))
        let hunks = try #require(lines.firstIndex(of: "WHERE TO LOOK"))
        #expect(lines[hunks + 1] == "no production hunks")
        #expect(try #require(lines.firstIndex { $0.hasPrefix("Tests (") }) > hunks)
        let first = try CLIRun.tdReview(arguments + ["--format", "json"])
        let second = try CLIRun.tdReview(arguments + ["--format", "json"])
        // NFR-1, E94: the two runs are byte-identical except the timing block, which they both carry.
        #expect(try TimingStrip.json(Data(first.stdout.utf8)) == TimingStrip.json(Data(second.stdout.utf8)))
        try Self.expectTiming(first.stdout)
        #expect(first.stdout.contains("\"findings\""))
        let errors = try SchemaValidator.standard().errors(in: Data(first.stdout.utf8))
        #expect(errors.isEmpty, "\(errors.prefix(10))")
        try Self.expectPinned(first.stdout)
        // RP-4: the comment leads with the open hunk view, its N4 row in the main table.
        let comment = try CLIRun.tdReview(arguments + ["--format", "markdown"])
        #expect(comment.status == ExitStatus.completed.rawValue)
        #expect(comment.stdout.hasPrefix(MarkdownComment.heading + ": `"))
        let open = try #require(comment.stdout.range(of: "**Where to look**"))
        let table = try #require(comment.stdout.range(of: "| Level |"))
        #expect(open.lowerBound < table.lowerBound)
        #expect(MarkdownInspection.bodyRows(comment.stdout).contains {
            $0.contains("/redOnHead()`") && $0.contains("N4 Red new test")
        })
        try Self.expectTimingBlocks(text: run.stdout, comment: comment.stdout)
    }

    /// E94: the timing block closes the text report, and the comment after A.2's footer.
    static func expectTimingBlocks(text: String, comment: String) throws {
        #expect(comment.hasSuffix("</details>\n"))
        #expect(comment.contains("<details><summary>Timing</summary>"))
        #expect(TimingStrip.markdown(comment).hasSuffix("</sub>\n"))
        #expect(text.contains("\n\n" + TimingRenderer.heading + "\n"))
        #expect(TimingStrip.text(text) != text)
    }

    /// E94: a real run's timing block: every Tier 0 arm built and ran, R11's head build+test is its
    /// resolution, build and own test run, and the multiplier is total ÷ head build+test.
    static func expectTiming(_ json: String) throws {
        let document = try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let timing = try #require(document["timing"] as? [String: Any])
        let total = try #require(timing["total_seconds"] as? Double)
        let head = try #require(timing["head_build_test_seconds"] as? Double)
        let multiplier = try #require(timing["multiplier"] as? Double)
        #expect(head > 0 && head < total)
        #expect(abs(multiplier - total / head) < 0.01)
        let arms = try #require(timing["arms"] as? [[String: Any]])
        #expect(arms.compactMap { $0["arm"] as? String } == ["R00", "R11"])
        for arm in arms {
            let build = try #require(arm["build"] as? [String: Any])
            #expect((build["times"] as? Int ?? 0) >= 2, "the bin-path query and at least one build")
            #expect((build["seconds"] as? Double ?? 0) > 0)
            let tests = try #require(arm["tests"] as? [[String: Any]])
            #expect(tests.compactMap { $0["channel"] as? String } == ["swift-testing"])
        }
        let r11 = try #require(arms.last)
        let parts = ["resolution", "build"].compactMap { (r11[$0] as? [String: Any])?["seconds"] as? Double }
        let tested = (r11["tests"] as? [[String: Any]] ?? []).compactMap { $0["seconds"] as? Double }
        #expect(abs(head - (parts + tested).reduce(0, +)) < 0.01)
    }
}
