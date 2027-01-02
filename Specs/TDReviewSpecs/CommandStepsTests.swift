import Foundation
import Gherkin
import GherkinTesting
import TDReviewCore
import Testing

/// The steps of Features/command fail on a wrong result, and the reports the scenarios judge without the command are
/// the command's own.
struct CommandStepsTests {
    private static let files = """
            Given Sources/Ledger/Ledger.swift at base is:
              \"""swift
              public func total() -> Int { 3 }
              \"""
            And Sources/Ledger/Ledger.swift at head is:
              \"""swift
              public func total() -> Int { 4 }
              \"""
            And Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
              \"""swift
              import Testing
              import Ledger
              @Test func totals() { #expect(total() == 3) }
              \"""

        """
    private static let results = """
            Given the tests give:
              | test                 | R00  | R11    |
              | LedgerTests/totals() | PASS | FAIL@A |

        """
    private static let version = "    When the command is \"td-review --version\"\n"
    private static let refused = "    When the command is \"td-review pr --tier 5\"\n"

    static let wrongResults: [GlueCase] = [
        wrong("another exit code", refused, "it exits with 0", saying: "It exits with 2"),
        wrong("a line it doesn't print", version, "it prints the lines:", saying: "has no such lines", text: "9.9"),
        wrong("a report where only errors should be", version, "it prints nothing but errors", saying: "isn't empty"),
        wrong(
            "another error", refused, "its errors have the lines:", saying: "--tier must be 0, 1 or 2",
            text: "Error: --tier must be 1"
        ),
        wrong(
            "another step", "    When the command is \"td-review pr --tier 0\"\n", "it says step by step:",
            saying: "old code: building", text: "writing the report"
        ),
        wrong("a word it doesn't print", version, "it mentions \"swift 6\"", saying: "doesn't mention \"swift 6\""),
        wrong("an error it does print", refused, "it does not mention \"--tier\"", saying: "mentions \"--tier\""),
        wrong(
            "a file in the checkout that wasn't there",
            "    When the command is \"td-review --version && touch notes.txt\"\n", "the checkout is as it was",
            saying: "notes.txt"
        ),
        // The shell starts the stand-in itself here, so nobody ends the process it leaves in the background.
        wrong(
            "a process left behind", "    When the command is \"td-review --version; swift test\"\n",
            "nothing it started is still running", saying: "still run: 1"
        ),
        wrong(
            "a folder left behind",
            "    When the command is \"td-review --version && mkdir -p $TMPDIR/td-review-arms/1\"\n",
            "its folder in the temporary directory is gone", saying: "still there: 1"
        ),
        wrong(
            "a folder that is gone", version, "its folder in the temporary directory is still there",
            saying: "still there: 0"
        ),
        wrong(
            "lock files left behind",
            "    When the command is \"td-review --version; swift build --build-tests\"\n",
            "the lock files of its builds are gone", saying: "still there: 4"
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "a command of others", fails: "the command is \"swift test\"", saying: "no command of TD-Review's",
            steps: files + "    When the command is \"swift test\""
        ),
        GlueCase(
            "an unknown signal", fails: "the command \"td-review pr\" is sent SIGKILL while it tests",
            saying: "is none of",
            steps: files + "    When the command \"td-review pr\" is sent SIGKILL while it tests"
        ),
        GlueCase(
            "an unknown stage", fails: "the command \"td-review pr\" is sent SIGINT while it sleeps",
            saying: "while it compares, builds or tests", steps: files
                + "    When the command \"td-review pr\" is sent SIGINT while it sleeps"
        ),
        GlueCase(
            "an unknown stage of an earlier run", fails: "the command \"td-review pr\" was killed while it sleeps",
            saying: "while it compares, builds or tests", steps: files
                + "    Given the command \"td-review pr\" was killed while it sleeps"
        ),
        GlueCase(
            "a run that ends too soon", fails: "the command \"td-review pr --tier 5\" is sent SIGINT while it tests",
            saying: "ended before it got to the tests", steps: files
                + "    When the command \"td-review pr --tier 5\" is sent SIGINT while it tests"
        ),
        GlueCase(
            "an option outside the command", fails: "the command is \"td-review pr\"", saying: "in the command itself",
            steps: files + "    Given the command line has --tier 0\n    When the command is \"td-review pr\""
        ),
        GlueCase(
            "an edit that changes nothing", fails: "the command is \"td-review classify\"", saying: "isn't edited",
            steps: files + """
                    Given the checkout has an edited Sources/Ledger/Ledger.swift:
                      \"""
                      public func total() -> Int { 4 }
                      \"""
                    When the command is "td-review classify"
                """
        ),
        GlueCase(
            "an untracked file git tracks", fails: "the command is \"td-review classify\"", saying: "so git tracks it",
            steps: files + """
                    Given the checkout has an untracked Sources/Ledger/Ledger.swift:
                      \"""
                      public func total() -> Int { 5 }
                      \"""
                    When the command is "td-review classify"
                """
        ),
        GlueCase(
            "a fork that isn't behind", fails: "the command is \"td-review classify\"",
            saying: "Say what upstream's main has", steps: files + """
                    Given origin is a fork that is behind, and the branch was made from upstream's main
                    When the command is "td-review classify"
                """
        ),
        GlueCase(
            "a result the stand-in can't give", fails: "the command is \"td-review pr\"",
            saying: "PASS and FAIL@A only",
            steps: files + results.replacing("FAIL@A", with: "CRASH ") + "    When the command is \"td-review pr\""
        ),
        GlueCase(
            "a result of no test there is", fails: "the command is \"td-review pr\"", saying: "a test there isn't",
            steps: files + results.replacing("totals()", with: "total() ") + "    When the command is \"td-review pr\""
        ),
        GlueCase(
            "a test the stand-in can't read", fails: "the command is \"td-review pr\"",
            saying: "the stand-in can't read",
            steps: files.replacing("@Test func", with: "@Test(\"Sum\") func")
                + "    When the command is \"td-review pr\""
        ),
        GlueCase(
            "a run that never started", fails: "nothing it started is still running", saying: "never started a build",
            steps: files + refused + "    Then nothing it started is still running"
        ),
    ]

    @Test("A wrong result fails its Then", arguments: wrongResults)
    func wrongResult(_ glue: GlueCase) async throws {
        try await glue.expectFailure()
    }

    @Test("A scenario that can't mean what it says fails", arguments: badScenarios)
    func badScenario(_ glue: GlueCase) async throws {
        try await glue.expectFailure()
    }

    @Test("td-review clean isn't run when it would work on other runs than the scenario's")
    func cleanOnOtherRuns() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("td-review-specs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tdReview = folder.appendingPathComponent("td-review")
        func check(root: String) throws {
            try Data("#!/bin/sh\necho 'would remove 0 run directories from \(root)'\n".utf8).write(to: tdReview)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tdReview.path)
            try TDReviewCommand.requireOwnRuns(tdReview, [:], folder: folder)
        }
        try check(root: folder.path + "/td-review-arms")
        #expect(throws: StepFailure.self) { try check(root: "/var/folders/x/T/td-review-arms") }
    }

    /// ``PullRequestJudge`` puts a report together as `td-review pr` does. What stands above the provenance is all most
    /// reviewers read, and it depends on neither the machine nor the time.
    @Test("The judged pull request has the report the command prints", arguments: [
        // The stand-in fails a test at its first `#expect`, and the judged pull request is told where that is.
        (results, """
                Given the failures are:
                  | test                 | cell | message            | place                                    |
                  | LedgerTests/totals() | R11  | Expectation failed | Tests/LedgerTests/LedgerTests.swift:3:23 |

            """),
        ("    Given the head revision does not build\n", """
                Given the tests give:
                  | test                 | R00  | R11         |
                  | LedgerTests/totals() | PASS | DNC(target) |

            """),
        // The new test isn't in the old commit, which the table shows with a dash.
        ("""
                Given Tests/LedgerTests/NewTests.swift at head is:
                  \"""swift
                  import Testing
                  import Ledger
                  @Test func four() { #expect(total() == 4) }
                  \"""
                And the tests give:
                  | test                 | R00  | R01    | R11    |
                  | LedgerTests/totals() | PASS |        | FAIL@A |
                  | LedgerTests/four()   |      | FAIL@A | PASS   |

            """, """
                Given the failures are:
                  | test                 | cell | message            | place                                    |
                  | LedgerTests/totals() | R11  | Expectation failed | Tests/LedgerTests/LedgerTests.swift:3:23 |
                  | LedgerTests/four()   | R01  | Expectation failed | Tests/LedgerTests/NewTests.swift:3:21    |

            """),
    ])
    func judgedReportIsTheCommands(steps: String, judgedToo: String) async throws {
        let judged = try await run(steps + judgedToo + "    When the pull request is judged")
        let ran = try await run(steps + "    When the command is \"td-review pr\"")
        let expected = try ran.command.requireResult().output.split(separator: "Provenance:").first
        let actual = try judged.review.text(of: .report).split(separator: "Provenance:").first
        #expect(actual == expected)
        #expect(actual?.contains("Evidence:") == true)
    }

    /// The world after the steps of a scenario that passes.
    private func run(_ steps: String) async throws -> SpecWorld {
        let source = "Feature: F\n  Scenario: S\n" + Self.files + steps + "\n"
        let pickle = try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "glue.feature")).first)
        // Only this scenario has it.
        nonisolated(unsafe) let world = SpecWorld()
        let result = await ScenarioRunner(registry: try SpecSteps.registry()) { world }.run(pickle)
        #expect(result.failure == nil)
        return world
    }

    private static func wrong(
        _ what: String, _ when: String, _ then: String, saying message: String, text: String? = nil
    ) -> GlueCase {
        let argument = text.map { "\n      \"\"\"\n      \($0)\n      \"\"\"" } ?? ""
        return GlueCase(what, fails: then, saying: message, steps: files + when + "    Then " + then + argument)
    }
}
