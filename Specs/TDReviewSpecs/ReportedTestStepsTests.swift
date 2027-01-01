import Testing

/// The steps Features/rules/classifier_contradiction adds to a row's fail on a test that is not reported as the
/// scenario says, and on a full run no report has.
struct ReportedTestStepsTests {
    private static let regression = """
            Given an unchanged test
            And its cells are R00 PASS and R11 FAIL@A
            When the row is judged

        """

    /// A structural edit after which the test fails on the old code: TD-Review corrects its class (CL-8).
    private static let corrected = """
            Given a modified-structural test
            And its cells are R00 PASS, R10 PASS, R01 FAIL@A and R11 PASS
            When the row is judged

        """

    static let wrongResults: [GlueCase] = [
        GlueCase(
            "another class", fails: "the test is reported as:", saying: "modified-assertive",
            steps: corrected + """
                    Then the test is reported as:
                      | class               | flags                    |
                      | modified-structural | classifier-contradiction |
                """
        ),
        GlueCase(
            "another direction", fails: "the test is reported as:", saying: "unknown",
            steps: corrected + """
                    Then the test is reported as:
                      | class              | direction |
                      | modified-assertive | stricter  |
                """
        ),
        GlueCase(
            "a flag left out", fails: "the test is reported as:", saying: "classifier-contradiction",
            steps: corrected + """
                    Then the test is reported as:
                      | class              | flags |
                      | modified-assertive |       |
                """
        ),
        GlueCase(
            "changed code it does not name", fails: "the test is reported as:", saying: "the rows differ",
            steps: regression + """
                    Then the test is reported as:
                      | class     | changed code                    |
                      | unchanged | Sources/Ledger/Ledger.swift:1-5 |
                """
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "every test run in a hybrid", fails: "its R01 is PASS when every test runs", saying: "Only R00 and R11",
            steps: "    Given its R01 is PASS when every test runs"
        ),
        GlueCase(
            "a selection with no hybrid to compare with", fails: "its R11 is PASS when every test runs",
            saying: "to compare with R01",
            steps: """
                    Given its cells are R00 PASS and R11 FAIL@A
                    And its R11 is PASS when every test runs
                """
        ),
        GlueCase(
            "a selection that changes nothing", fails: "its R11 is PASS when every test runs", saying: "in both runs",
            steps: """
                    Given its cells are R01 PASS and R11 PASS
                    And its R11 is PASS when every test runs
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
