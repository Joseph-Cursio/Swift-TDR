import Testing

/// The steps Features/rules/known_flaky adds to a run's fail on a test that is not what the scenario says.
struct KnownFlakyStepsTests {
    /// A pull request that changes production code, with a test that passes on both sides: nothing.
    private static let quiet = """
            Given the pull request changes Sources/Ledger/Ledger.swift
            And the tests are:
              | test                | class     | R00  | R11  |
              | LedgerTests/total() | unchanged | PASS | PASS |

        """

    private static let testsFindings = "the tests' findings are:"

    /// Two tests start to fail, and the first is on the known-flaky list.
    private static let listed = """
            Given the .td-review.yml:
              \"\"\"yaml
              known_flaky: [LedgerTests/add()]
              \"\"\"
            And the pull request changes Tests/LedgerTests/LedgerTests.swift
            And the tests are:
              | test                | class     | R00  | R11    |
              | LedgerTests/add()   | unchanged | PASS | FAIL@A |
              | LedgerTests/total() | unchanged | PASS | FAIL@A |
            When the run is judged

        """

    static let wrongResults: [GlueCase] = [
        GlueCase(
            "a test left out", fails: testsFindings, saying: "LedgerTests/total()",
            steps: listed + """
                    Then the tests' findings are:
                      | test              | level |
                      | LedgerTests/add() | note  |
                """
        ),
        GlueCase(
            "a listed test's finding not demoted", fails: testsFindings, saying: "U2 Regression demoted",
            steps: listed + """
                    Then the tests' findings are:
                      | test                | finding       |
                      | LedgerTests/add()   | U2 Regression |
                      | LedgerTests/total() | U2 Regression |
                """
        ),
        GlueCase(
            "another level for a test", fails: testsFindings, saying: "suspicious",
            steps: listed + """
                    Then the tests' findings are:
                      | test                | level |
                      | LedgerTests/add()   | note  |
                      | LedgerTests/total() | note  |
                """
        ),
        GlueCase(
            "a note left out", fails: testsFindings, saying: "known-flaky (CF-2)",
            steps: listed + """
                    Then the tests' findings are:
                      | test                | note                   |
                      | LedgerTests/add()   | unconfirmed (parallel) |
                      | LedgerTests/total() | unconfirmed (parallel) |
                """
        ),
        GlueCase(
            "a recorded finding left out", fails: testsFindings, saying: "U2, known-flaky",
            steps: listed + """
                    Then the tests' findings are:
                      | test                | recorded    |
                      | LedgerTests/add()   | known-flaky |
                      | LedgerTests/total() | U2          |
                """
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "a new test renamed", fails: "the tests are:", saying: "wasn't renamed",
            steps: """
                    Given the tests are:
                      | test                | test at base      | class | R01    | R11  |
                      | LedgerTests/total() | LedgerTests/sum() | new   | FAIL@A | PASS |
                """
        ),
        GlueCase(
            "a setting that judging doesn't read", fails: "the run is judged", saying: "sets tier",
            steps: quiet + """
                    And the .td-review.yml:
                      \"\"\"yaml
                      tier: 1
                      \"\"\"
                    When the run is judged
                """
        ),
        GlueCase(
            "a command line, and no file", fails: "the run is judged", saying: "doesn't say what the .td-review.yml is",
            steps: quiet + """
                    And the command line has --tier 0
                    When the run is judged
                """
        ),
        GlueCase(
            "a file TD-Review refuses", fails: "the run is judged", saying: "TD-Review refuses the file",
            steps: quiet + """
                    And the .td-review.yml:
                      \"\"\"yaml
                      known_flaky: LedgerTests/total()
                      \"\"\"
                    When the run is judged
                """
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
