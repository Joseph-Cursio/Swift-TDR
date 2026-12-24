import Testing

/// The steps of Features/rules fail on a row that is not what the scenario says.
struct RowStepsTests {
    private static let regression = """
            Given an unchanged test
            And its cells are R00 PASS and R11 FAIL@A
            When the row is judged

        """

    static let wrongResults: [GlueCase] = [
        GlueCase(
            "another rule", fails: "the primary finding is U1 at level suspicious", saying: "| U2   | suspicious |",
            steps: regression + "    Then the primary finding is U1 at level suspicious"
        ),
        GlueCase(
            "another level", fails: "the primary finding is U2 at level note", saying: "| U2   | suspicious |",
            steps: regression + "    Then the primary finding is U2 at level note"
        ),
        GlueCase(
            "another text", fails: "it reads \"U2 Held\"", saying: "U2 Regression",
            steps: regression + "    Then it reads \"U2 Held\""
        ),
        GlueCase(
            "part of the text", fails: "it reads \"Regression\"", saying: "U2 Regression",
            steps: regression + "    Then it reads \"Regression\""
        ),
        GlueCase(
            "a finding that was not recorded", fails: "the recorded findings are:", saying: "U2",
            steps: regression + """
                    Then the recorded findings are:
                      | rule | level      |
                      | U2   | suspicious |
                      | U1   | neutral    |
                """
        ),
        GlueCase(
            "a recorded finding left out", fails: "the recorded findings are:", saying: "S3",
            steps: """
                    Given a support-affected test
                    And its cells are R00 PASS, R10 FAIL@A, R01 PASS and R11 PASS
                    When the row is judged
                    Then the recorded findings are:
                      | rule | level           |
                      | S3   | most-suspicious |
                """
        ),
        GlueCase(
            "the recorded findings in another order", fails: "the recorded findings are:", saying: "the rows differ",
            steps: """
                    Given a support-affected test
                    And its cells are R00 PASS, R10 FAIL@A, R01 PASS and R11 PASS
                    When the row is judged
                    Then the recorded findings are:
                      | rule | level           |
                      | U2   | suspicious      |
                      | S3   | most-suspicious |
                """
        ),
        GlueCase(
            "a note that was not made", fails: "the recorded findings are:", saying: "the rows differ",
            steps: regression + """
                    Then the recorded findings are:
                      | rule | note                       |
                      | U2   | passed-or-skipped (xctest) |
                """
        ),
        GlueCase(
            "the wrong one of two matching rules", fails: "the primary finding is M10 at level verify",
            saying: "| M3   | verify |",
            steps: """
                    When a row matches both M10 and M3
                    Then the primary finding is M10 at level verify
                """
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "a cell the row reads is left out", fails: "the row is judged", saying: "reads R00, R11",
            steps: """
                    Given an unchanged test
                    And its only cell is R11 PASS
                    When the row is judged
                """
        ),
        GlueCase(
            "a cell the tier never runs", fails: "the row is judged", saying: "At tier 0",
            steps: """
                    Given a new test
                    And the run is at tier 0
                    And its cells are R01 PASS and R11 PASS
                    When the row is judged
                """
        ),
        GlueCase(
            "a cell given twice", fails: "its cells are R00 PASS and R00 PASS", saying: "gives R00 twice",
            steps: """
                    Given an unchanged test
                    And its cells are R00 PASS and R00 PASS
                """
        ),
        GlueCase(
            "a cell with another name", fails: "its only cell is R12 PASS", saying: "is no cell",
            steps: "    Given its only cell is R12 PASS"
        ),
        GlueCase(
            "an outcome the report never prints", fails: "its only cell is R11 fail", saying: "is no outcome",
            steps: "    Given its only cell is R11 fail"
        ),
        GlueCase(
            "a class there is not", fails: "a deleted test", saying: "is no change class",
            steps: "    Given a deleted test"
        ),
        GlueCase(
            "a direction there is not", fails: "the edit to its assertions is weaker", saying: "is no direction",
            steps: "    Given the edit to its assertions is weaker"
        ),
        GlueCase(
            "a modified-assertive test without its direction", fails: "the row is judged", saying: "for no other",
            steps: """
                    Given a modified-assertive test
                    And its cells are R00 PASS, R10 PASS, R01 PASS and R11 PASS
                    When the row is judged
                """
        ),
        GlueCase(
            "a direction on a test with no assertion edit", fails: "the row is judged", saying: "for no other",
            steps: """
                    Given a modified-structural test
                    And the edit to its assertions is looser
                    And its cells are R00 PASS, R10 PASS, R01 PASS and R11 PASS
                    When the row is judged
                """
        ),
        GlueCase(
            "a result from a build that failed", fails: "the row is judged", saying: "R00 needs the build that failed",
            steps: """
                    Given an unchanged test
                    And the base revision does not build
                    And its cells are R00 PASS and R11 PASS
                    When the row is judged
                """
        ),
        GlueCase(
            "a hybrid's result from a build that failed", fails: "the row is judged",
            saying: "R10 needs the build that failed",
            steps: """
                    Given a dropped test
                    And the head revision does not build
                    And its cells are R00 PASS and R10 SKIPPED
                    When the row is judged
                """
        ),
        GlueCase(
            "a hybrid's result beside a base that does not build", fails: "the row is judged",
            saying: "neither R01 nor R10",
            steps: """
                    Given a new test
                    And the base revision does not build
                    And its cells are R01 DNC(target) and R11 PASS
                    When the row is judged
                """
        ),
        GlueCase(
            "changed code in a pull request that changes only tests", fails: "the row is judged",
            saying: "changes only tests",
            steps: """
                    Given a dropped test
                    And the pull request changes only tests
                    And it is the only test that names the changed code
                    And its cells are R00 PASS and R10 PASS
                    When the row is judged
                """
        ),
        GlueCase(
            "copies of a test that is still there", fails: "the row is judged", saying: "Only a dropped test",
            steps: """
                    Given a silenced test
                    And two new tests with the same body name the same changed code
                    And its cells are R00 PASS and R10 FAIL@A
                    When the row is judged
                """
        ),
        GlueCase(
            "compile errors that name code no step gave", fails: "the row is judged", saying: "\"That code\" is none",
            steps: """
                    Given a dropped test
                    And its compile errors name that code
                    And its cells are R00 PASS and R10 DNC(unit)
                    When the row is judged
                """
        ),
        GlueCase(
            "compile errors in a test that compiled", fails: "the row is judged", saying: "whose R10 is DNC(unit)",
            steps: """
                    Given a dropped test
                    And it is the only test that names the changed code
                    And its compile errors name that code
                    And its cells are R00 PASS and R10 PASS
                    When the row is judged
                """
        ),
        GlueCase(
            "a tier there is not", fails: "the run is at tier 3", saying: "The tiers are 0, 1 and 2",
            steps: "    Given the run is at tier 3"
        ),
        GlueCase(
            "a rule there is not", fails: "a row matches both U1 and U99", saying: "is no rule of the table",
            steps: "    When a row matches both U1 and U99"
        ),
        GlueCase(
            "no test", fails: "the row is judged", saying: "No test yet",
            steps: "    When the row is judged"
        ),
        GlueCase(
            "nothing judged", fails: "it reads \"U1 Held\"", saying: "Nothing was judged yet",
            steps: "    Then it reads \"U1 Held\""
        ),
        GlueCase(
            "a column there is not", fails: "the recorded findings are:", saying: "a column \"why\"",
            steps: regression + """
                    Then the recorded findings are:
                      | rule | why |
                      | U2   |     |
                """
        ),
        GlueCase(
            "a table of rule IDs alone", fails: "the recorded findings are:", saying: "only the column \"rule\"",
            steps: regression + """
                    Then the recorded findings are:
                      | rule |
                      | U2   |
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
