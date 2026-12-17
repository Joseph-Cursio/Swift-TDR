import Testing

/// The steps of Features/rules/whole_run fail on a run that is not what the scenario says.
struct RunStepsTests {
    /// A pull request that changes only a test file, after which a test fails: C2 and C3.
    private static let moved = """
            Given the pull request changes Tests/LedgerTests/LedgerTests.swift
            And the tests are:
              | test                | class     | R00  | R11    |
              | LedgerTests/total() | unchanged | PASS | FAIL@A |
            When the run is judged

        """

    /// A pull request that changes production code, with a test that passes on both sides: nothing.
    private static let quiet = """
            Given the pull request changes Sources/Ledger/Ledger.swift
            And the tests are:
              | test                | class     | R00  | R11  |
              | LedgerTests/total() | unchanged | PASS | PASS |

        """

    /// The same, with a test that starts to fail.
    private static let regression = """
            Given the pull request changes Sources/Ledger/Ledger.swift
            And the tests are:
              | test                | class     | R00  | R11    |
              | LedgerTests/total() | unchanged | PASS | FAIL@A |

        """

    static let wrongResults: [GlueCase] = [
        GlueCase(
            "a finding left out", fails: "the run's findings are:", saying: "C2",
            steps: moved + """
                    Then the run's findings are:
                      | rule | level   |
                      | C3   | neutral |
                """
        ),
        GlueCase(
            "a finding that was not made", fails: "the run's findings are:", saying: "C4",
            steps: moved + """
                    Then the run's findings are:
                      | rule | level      |
                      | C2   | suspicious |
                      | C3   | neutral    |
                      | C4   | suspicious |
                """
        ),
        GlueCase(
            "another level", fails: "the run's findings are:", saying: "suspicious",
            steps: moved + """
                    Then the run's findings are:
                      | rule | level   |
                      | C2   | note    |
                      | C3   | neutral |
                """
        ),
        GlueCase(
            "another title", fails: "the run's findings are:", saying: "Test-only PR",
            steps: moved + """
                    Then the run's findings are:
                      | rule | title                           |
                      | C2   | Test-only change moved outcomes |
                      | C3   | Tests only                      |
                """
        ),
        GlueCase(
            "another count", fails: "the run's findings are:", saying: "1 test(s)",
            steps: moved + """
                    Then the run's findings are:
                      | rule | evidence                                  |
                      | C2   | 2 test(s) read differently in R00 and R11 |
                      | C3   |                                           |
                """
        ),
        GlueCase(
            "another test", fails: "the run's findings are:", saying: "LedgerTests/total()",
            steps: moved + """
                    Then the run's findings are:
                      | rule | tests             |
                      | C2   | LedgerTests/add() |
                      | C3   |                   |
                """
        ),
        GlueCase(
            "no findings where there are two", fails: "the run has no findings", saying: "C2",
            steps: moved + "    Then the run has no findings"
        ),
        GlueCase(
            "a provenance line there is not", fails: "the provenance says \"coverage: aggregate\"",
            saying: "coverage: none",
            steps: moved + "    Then the provenance says \"coverage: aggregate\""
        ),
        GlueCase(
            "part of a provenance line", fails: "the provenance says \"coverage\"", saying: "no such line",
            steps: moved + "    Then the provenance says \"coverage\""
        ),
        GlueCase(
            "another count in the headline",
            fails: "the headline says \"0 of 1 tests change outcome between old and new code.\"",
            saying: "1 of 1 tests change outcome",
            steps: moved + "    Then the headline says \"0 of 1 tests change outcome between old and new code.\""
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "no change", fails: "the run is judged", saying: "No change yet",
            steps: """
                    Given the tests are:
                      | test                | class     | R00  | R11  |
                      | LedgerTests/total() | unchanged | PASS | PASS |
                    When the run is judged
                """
        ),
        GlueCase(
            "no tests", fails: "the run is judged", saying: "No tests yet",
            steps: """
                    Given the pull request changes Package.swift
                    When the run is judged
                """
        ),
        GlueCase(
            "nothing judged", fails: "the run has no findings", saying: "Nothing was judged yet",
            steps: quiet + "    Then the run has no findings"
        ),
        GlueCase(
            "a table of no findings", fails: "the run's findings are:", saying: "the run has no findings",
            steps: quiet + """
                    When the run is judged
                    Then the run's findings are:
                      | rule | level |
                """
        ),
        GlueCase(
            "a file changed twice", fails: "the pull request changes Sources/Ledger/Ledger.swift",
            saying: "changes Sources/Ledger/Ledger.swift twice",
            steps: """
                    Given the pull request changes Sources/Ledger/Ledger.swift
                    And the pull request changes Sources/Ledger/Ledger.swift
                """
        ),
        GlueCase(
            "production code in no module", fails: "the pull request changes Sources/Ledger.swift",
            saying: "has no module", steps: "    Given the pull request changes Sources/Ledger.swift"
        ),
        GlueCase(
            "a cell the class reads is left out", fails: "the tests are:", saying: "reads R00, R11",
            steps: """
                    Given the tests are:
                      | test                | class     | R00  | R11 |
                      | LedgerTests/total() | unchanged | PASS |     |
                """
        ),
        GlueCase(
            "a test given twice", fails: "the tests are:", saying: "LedgerTests/total() twice",
            steps: """
                    Given the tests are:
                      | test                | class     | R00  | R11  |
                      | LedgerTests/total() | unchanged | PASS | PASS |
                      | LedgerTests/total() | unchanged | PASS | PASS |
                """
        ),
        GlueCase(
            "a test with no target", fails: "the tests are:", saying: "is no test",
            steps: """
                    Given the tests are:
                      | test    | class     | R00  | R11  |
                      | total() | unchanged | PASS | PASS |
                """
        ),
        GlueCase(
            "an edit to the assertions, which no rule here reads", fails: "the tests are:",
            saying: "can be modified-structural",
            steps: """
                    Given the tests are:
                      | test                | class              | R00  | R10  | R01  | R11  |
                      | LedgerTests/total() | modified-assertive | PASS | PASS | PASS | PASS |
                """
        ),
        GlueCase(
            "changed code and a changed outcome, and no modules", fails: "the run is judged",
            saying: "say which modules", steps: regression + "    When the run is judged"
        ),
        GlueCase(
            "a test target whose modules are left out", fails: "the run is judged",
            saying: "doesn't say what LedgerTests uses",
            steps: regression + """
                    And the modules each test target uses are:
                      | test target  | modules |
                      | InvoiceTests | Invoice |
                    When the run is judged
                """
        ),
        GlueCase(
            "modules read from targets that can't be read", fails: "the run is judged", saying: "can't be read",
            steps: regression + """
                    And the modules each test target uses are:
                      | test target | modules |
                      | LedgerTests | Ledger  |
                    And the targets can't be read from Package.swift
                    When the run is judged
                """
        ),
        GlueCase(
            "a crash in an arm there is not",
            fails: "a test process of R12 crashed with no test running", saying: "is no arm",
            steps: "    Given a test process of R12 crashed with no test running"
        ),
        GlueCase(
            "a crash while tests ran that have a result",
            fails: "a test process of R11 crashed while LedgerTests/total() and LedgerTests/total() ran, and neither "
                + "crashes alone",
            saying: "its R11 is UNATTRIBUTED",
            steps: quiet + "    And a test process of R11 crashed while LedgerTests/total() and LedgerTests/total() "
                + "ran, and neither crashes alone"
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
