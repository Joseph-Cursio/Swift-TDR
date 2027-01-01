import Testing

/// The steps of Features/command/what_the_code_can_see fail on a wrong result.
struct EnvironmentStepsTests {
    private static let files = """
            Given Tests/LedgerTests/LedgerTests.swift, the same at base and head, is:
              \"""swift
              import Testing
              @Test func totals() { #expect([1, 2].count == 2) }
              \"""
            And the shell has the variable LEDGER_MODE with the value "practice"

        """
    // The shell starts the stand-in itself, so no build and no run of the tests has TD-Review's list of variables.
    private static let swift = "    When the command is \"td-review --version; swift build --build-tests"

    static let wrongResults: [GlueCase] = [
        GlueCase(
            "a variable the tests don't get", fails: "the builds and the tests get LEDGER_MODE",
            saying: "LEDGER_MODE is unset where it tests: 1 of 1", steps: files + swift
                + "; env -u LEDGER_MODE swift test\"\n    Then the builds and the tests get LEDGER_MODE"
        ),
        GlueCase(
            "a variable the builds get", fails: "neither the builds nor the tests get LEDGER_MODE",
            saying: "LEDGER_MODE is set where it builds: 1 of 1", steps: files + swift
                + "; env -u LEDGER_MODE swift test\"\n    Then neither the builds nor the tests get LEDGER_MODE"
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "a command that builds nothing", fails: "neither the builds nor the tests get LEDGER_MODE",
            saying: "The command started nothing that builds", steps: files
                + "    When the command is \"td-review --version\"\n"
                + "    Then neither the builds nor the tests get LEDGER_MODE"
        ),
        GlueCase(
            "a variable the shell doesn't have", fails: "neither the builds nor the tests get LEDGER_MOOD",
            saying: "The scenario's shell has no variable LEDGER_MOOD", steps: files
                + "    When the command is \"td-review --version\"\n"
                + "    Then neither the builds nor the tests get LEDGER_MOOD"
        ),
        GlueCase(
            "a variable given twice", fails: "the shell has the variable LEDGER_MODE with the value \"live\"",
            saying: "gives LEDGER_MODE twice", steps: files
                + "    And the shell has the variable LEDGER_MODE with the value \"live\""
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
}
