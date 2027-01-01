import Gherkin
import Testing

/// The steps of Features/report fail on a wrong result, and on a pull request that can't be as the scenario says.
struct ReportStepsTests {
    private static let code = "Sources/Ledger/Ledger.swift"
    private static let testFile = "Tests/LedgerTests/LedgerTests.swift"
    private static let oldCode = file("\(code) at base is:", "public func total() -> Int { 3 }")
    private static let newCode = file("\(code) at head is:", "public func total() -> Int { 4 }")
    private static let test = file(
        "\(testFile), the same at base and head, is:",
        "import Testing\n      import Ledger\n      @Test func totals() { #expect(total() == 3) }"
    )
    private static let change = oldCode + newCode + test
    private static let judged = "    When the pull request is judged\n"
    /// The test starts to fail.
    private static let broken = change + results("| PASS | FAIL@A |") + judged
    private static let slept = """
            Given the arms took, in seconds:
              | arm | tests |
              | R11 | 5     |
            And the whole run took 20 seconds, 10 of them asleep
            When the time is written down

        """

    static let wrongResults: [GlueCase] = [
        wrong(
            "changed code in another line", broken, "the report shows where to look:",
            saying: "Ledger.swift:1-1  total()", text: "Ledger.swift:2-2  total()"
        ),
        wrong(
            "a line cut short", broken, "the headline has the lines:", saying: "has no such lines",
            text: "1 of 1 tests change outcome"
        ),
        wrong(
            "a line with another number", slept, "the timing has the lines:", saying: "total 20.0 s",
            text: "total 10.0 s"
        ),
        wrong("a missing word", broken, "the comment mentions \"@octocat\"", saying: "doesn't mention \"@octocat\""),
        wrong("a word it has", broken, "the JSON does not mention \"totals()\"", saying: "mentions \"totals()\""),
        wrong("a sleep left out", slept, "the timing does not mention \"asleep\"", saying: "mentions \"asleep\""),
        // Only `--all` lists a test whose result didn't change.
        wrong(
            "a test the report leaves out", change + results("| PASS | PASS |") + judged,
            "the report does not mention \"LedgerTests/totals()\"", saying: "mentions \"LedgerTests/totals()\""
        ),
        wrong(
            "two parts in another order", broken, "in the report, \"Provenance:\" comes before \"Tests (1):\"",
            saying: "has \"Tests (1):\" before \"Provenance:\""
        ),
        wrong(
            "a part that isn't there", broken, "in the report, \"Tests (1):\" comes before \"Timing\"",
            saying: "doesn't mention \"Timing\""
        ),
        wrong(
            "a word that is outside code too", broken, "the comment has no \"Why flagged\" outside code",
            saying: "mentions \"Why flagged\""
        ),
        // The steps of Features/rules/whole_run read the judged pull request too.
        wrong(
            "another headline", broken, "the headline says \"0 of 1 tests change outcome between old and new code.\"",
            saying: "1 of 1 tests change outcome"
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "a file given twice", fails: "\(code) at base is:", saying: "at base twice", steps: oldCode + oldCode
        ),
        GlueCase(
            "Swift that doesn't parse", fails: "\(code) at base is:", saying: "doesn't parse",
            steps: file("\(code) at base is:", "public func total( {")
        ),
        GlueCase(
            "a file outside the repository", fails: "../Ledger.swift at base is:",
            saying: "is no file of the repository", steps: file("../Ledger.swift at base is:", "let rate = 1")
        ),
        GlueCase(
            "a test without a result", fails: "the pull request is judged", saying: "tests are LedgerTests/totals()",
            steps: change + judged
        ),
        GlueCase(
            "a cell too many", fails: "the pull request is judged", saying: "unchanged test's row reads R00, R11",
            steps: change + results("| PASS | FAIL@A | PASS |", cells: "| R00  | R11    | R01  |") + judged
        ),
        GlueCase(
            "a failure of a test that passes", fails: "the failures are:", saying: "has no failure",
            steps: results("| PASS | FAIL@A |") + failure("R00", "Tests/LedgerTests/LedgerTests.swift:3:23")
        ),
        GlueCase(
            "a failure in no line", fails: "the failures are:", saying: "is no place",
            steps: results("| PASS | FAIL@A |") + failure("R11", "LedgerTests.swift")
        ),
        GlueCase(
            "a file that isn't committed", fails: "the pull request is judged", saying: "Only commits are judged",
            steps: change + file("the checkout has an edited \(code):", "public func total() -> Int { 5 }") + judged
        ),
        GlueCase(
            "tests given by their class too", fails: "the pull request is judged", saying: "leave out the steps",
            steps: change + "    Given the pull request changes \(code)\n" + judged
        ),
        GlueCase(
            "a .td-review.yml of the config steps", fails: "the pull request is judged",
            saying: "a file of the pull request", steps: change + "    Given no .td-review.yml\n" + judged
        ),
        GlueCase(
            "a variable that nothing would read", fails: "the pull request is judged", saying: "Nothing runs here",
            steps: change + "    Given the shell has the variable RATES_KEY with the value \"practice\"\n" + judged
        ),
        GlueCase(
            "a part the report hasn't", fails: "the summary mentions \"total\"", saying: "is no part of the report",
            steps: broken + "    Then the summary mentions \"total\""
        ),
        GlueCase(
            "a time of nothing", fails: "the arms took, in seconds:", saying: "is no time",
            steps: """
                    Given the arms took, in seconds:
                      | arm | tests |
                      | R11 | 0     |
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

    private static func wrong(
        _ what: String, _ steps: String, _ then: String, saying message: String, text: String? = nil
    ) -> GlueCase {
        let argument = text.map { "\n      \"\"\"\n      \($0)\n      \"\"\"" } ?? ""
        return GlueCase(what, fails: then, saying: message, steps: steps + "    Then " + then + argument)
    }

    /// A step with a file's text.
    private static func file(_ step: String, _ text: String) -> String {
        "    Given \(step)\n      \"\"\"swift\n      \(text)\n      \"\"\"\n"
    }

    private static func results(_ row: String, cells: String = "| R00  | R11    |") -> String {
        """
            Given the tests give:
              | test                 \(cells)
              | LedgerTests/totals() \(row)

        """
    }

    private static func failure(_ cell: String, _ place: String) -> String {
        """
            Given the failures are:
              | test                 | cell    | message            | place    |
              | LedgerTests/totals() | \(cell) | Expectation failed | \(place) |
        """
    }
}
