import Testing

/// The steps Features/rules/headline and repeats add to a run's fail on a run that is not what the scenario says.
struct RepeatStepsTests {
    private static let runAgain = "the tests run again are:"
    private static let laterRuns = "the runs after the first give:"

    /// A pull request that changes production code, after which one of two tests fails.
    private static let regression = """
            Given the pull request changes Sources/Ledger/Ledger.swift
            And the modules each test target uses are:
              | test target | modules |
              | LedgerTests | Ledger  |
            And the tests are:
              | test                | class     | R00  | R11    |
              | LedgerTests/add()   | unchanged | PASS | PASS   |
              | LedgerTests/total() | unchanged | PASS | FAIL@A |

        """

    static let wrongResults: [GlueCase] = [
        GlueCase(
            "a cell left out", fails: runAgain, saying: "R00, R11",
            steps: regression + """
                    When the run is judged
                    Then the tests run again are:
                      | test                | cells |
                      | LedgerTests/total() | R11   |
                """
        ),
        GlueCase(
            "a test that is not run again", fails: runAgain, saying: "LedgerTests/add()",
            steps: regression + """
                    When the run is judged
                    Then the tests run again are:
                      | test                | cells    |
                      | LedgerTests/add()   | R00, R11 |
                      | LedgerTests/total() | R00, R11 |
                """
        ),
        GlueCase(
            "no test where there is one", fails: "no test is run again", saying: "LedgerTests/total()",
            steps: regression + """
                    When the run is judged
                    Then no test is run again
                """
        ),
        GlueCase(
            "a regression that a later run passes", fails: "the tests' findings are:", saying: "FLAKY(2/3)",
            steps: regression + """
                    And the runs after the first give:
                      | test                | cell | second | third  |
                      | LedgerTests/total() | R11  | PASS   | FAIL@A |
                    When the run is judged
                    Then the tests' findings are:
                      | test                | finding       |
                      | LedgerTests/add()   | U1 Held       |
                      | LedgerTests/total() | U2 Regression |
                """
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "no test run again, as a table", fails: runAgain, saying: "no test is run again",
            steps: regression + """
                    When the run is judged
                    Then the tests run again are:
                      | test | cells |
                """
        ),
        GlueCase(
            "nothing judged", fails: "no test is run again", saying: "Nothing was judged yet",
            steps: regression + "    Then no test is run again"
        ),
        GlueCase(
            "a later result of a test that is run once", fails: "the run is judged",
            saying: "R11 of LedgerTests/add() isn't run again",
            steps: regression + """
                    And the runs after the first give:
                      | test              | cell | second | third |
                      | LedgerTests/add() | R11  | FAIL@A | PASS  |
                    When the run is judged
                """
        ),
        GlueCase(
            "a later result of a test there is not", fails: "the run is judged",
            saying: "R11 of LedgerTests/sum() isn't run again",
            steps: regression + """
                    And the runs after the first give:
                      | test              | cell | second | third |
                      | LedgerTests/sum() | R11  | FAIL@A | PASS  |
                    When the run is judged
                """
        ),
        GlueCase(
            "a cell given twice", fails: laterRuns, saying: "R11 of LedgerTests/total() twice",
            steps: """
                    Given the runs after the first give:
                      | test                | cell | second | third |
                      | LedgerTests/total() | R11  | FAIL@A | PASS  |
                      | LedgerTests/total() | R11  | PASS   | PASS  |
                """
        ),
        GlueCase(
            "a third result left out", fails: laterRuns, saying: "a second and a third result",
            steps: """
                    Given the runs after the first give:
                      | test                | cell | second |
                      | LedgerTests/total() | R11  | FAIL@A |
                """
        ),
        GlueCase(
            "a later result no single run gives", fails: laterRuns, saying: "can't give FLAKY(2/3)",
            steps: """
                    Given the runs after the first give:
                      | test                | cell | second     | third |
                      | LedgerTests/total() | R11  | FLAKY(2/3) | PASS  |
                """
        ),
        GlueCase(
            "a result that later runs already gave", fails: "no test is run again", saying: "run again already",
            steps: """
                    Given the pull request changes Sources/Ledger/Ledger.swift
                    And the tests are:
                      | test                | class     | R00  | R11        |
                      | LedgerTests/total() | unchanged | PASS | FLAKY(2/3) |
                    When the run is judged
                    Then no test is run again
                """
        ),
        GlueCase(
            "a hybrid's result beside a broken base", fails: "the run is judged", saying: "neither R01 nor R10",
            steps: """
                    Given the pull request changes Sources/Ledger/Ledger.swift
                    And the tests are:
                      | test                | class   | R00    | R10    |
                      | LedgerTests/total() | dropped | FAIL@A | FAIL@A |
                    When the run is judged
                """
        ),
        GlueCase(
            "a hybrid's result left out beside a base that is fine", fails: "the run is judged",
            saying: "reads R00, R10",
            steps: """
                    Given the pull request changes Sources/Ledger/Ledger.swift
                    And the tests are:
                      | test                | class   | R00  |
                      | LedgerTests/total() | dropped | PASS |
                    When the run is judged
                """
        ),
        GlueCase(
            "a crash in an arm the tier leaves out", fails: "the run is judged", saying: "R10 ran no test process",
            steps: """
                    Given the run is at tier 0
                    And the pull request changes Sources/Ledger/Ledger.swift
                    And the tests are:
                      | test                | class     | R00  | R11  |
                      | LedgerTests/total() | unchanged | PASS | PASS |
                    And a test process of R10 crashed with no test running
                    When the run is judged
                """
        ),
        GlueCase(
            "a crash in a hybrid that has no test to run", fails: "the run is judged",
            saying: "R10 ran no test process",
            steps: """
                    Given the pull request changes Sources/Ledger/Ledger.swift
                    And the tests are:
                      | test                | class     | R00  | R11  |
                      | LedgerTests/total() | unchanged | PASS | PASS |
                    And a test process of R10 crashed with no test running
                    When the run is judged
                """
        ),
        GlueCase(
            "a flaky result beside a broken base", fails: "the run is judged", saying: "so no cell is FLAKY",
            steps: """
                    Given the pull request changes Sources/Ledger/Ledger.swift
                    And the tests are:
                      | test                | class     | R00    | R11        |
                      | LedgerTests/add()   | unchanged | PASS   | FLAKY(2/3) |
                      | LedgerTests/total() | unchanged | FAIL@A | FAIL@A     |
                    When the run is judged
                """
        ),
        GlueCase(
            "a test that does not compile on the base", fails: "the run is judged", saying: "breaks the base",
            steps: """
                    Given the pull request changes Sources/Ledger/Ledger.swift
                    And the tests are:
                      | test                | class     | R00       | R11  |
                      | LedgerTests/total() | unchanged | DNC(unit) | PASS |
                    When the run is judged
                """
        ),
        GlueCase(
            "the tier after the tests", fails: "the run is at tier 0", saying: "before its tests",
            steps: regression + "    And the run is at tier 0"
        ),
        GlueCase(
            "a framework there is not", fails: "the tests are:", saying: "is no framework",
            steps: """
                    Given the tests are:
                      | test                | class     | framework | R00  | R11  |
                      | LedgerTests/total() | unchanged | quick     | PASS | PASS |
                """
        ),
        GlueCase(
            "an XCTest test in no class", fails: "the tests are:", saying: "is in a class",
            steps: """
                    Given the tests are:
                      | test                  | class     | framework | R00  | R11  |
                      | LedgerTests/testTotal | unchanged | xctest    | PASS | PASS |
                """
        ),
        GlueCase(
            "a result from code that does not build", fails: "the run is judged",
            saying: "R11 needs the build that failed",
            steps: regression + """
                    And the head revision does not build
                    When the run is judged
                """
        ),
        GlueCase(
            "a build that nothing broke", fails: "the run is judged", saying: "nothing can have broken the build",
            steps: """
                    Given the pull request changes Tests/LedgerTests/LedgerTests.swift
                    And the head revision does not build
                    And the tests are:
                      | test                | class     | R00  | R11         |
                      | LedgerTests/total() | unchanged | PASS | DNC(target) |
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
