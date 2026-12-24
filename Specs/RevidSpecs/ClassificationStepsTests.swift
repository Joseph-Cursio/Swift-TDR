import Testing

/// The steps of Features/classification fail on classes that are not what the scenario says.
struct ClassificationStepsTests {
    private static let loosened = testFile("@Test func total() { #expect(ledger.total == 3) }", at: "base")
        + testFile("@Test func total() { #expect(ledger.total <= 3) }", at: "head")
        + "    When the tests are classified\n"

    static let wrongResults: [GlueCase] = [
        wrongTable(
            "another class", saying: "modified-assertive",
            header: "| test | class |", row: "| LedgerTests/total() | unchanged |"
        ),
        wrongTable(
            "another direction", saying: "looser",
            header: "| test | direction |", row: "| LedgerTests/total() | stricter |"
        ),
        wrongTable(
            "another reason", saying: "== → <=",
            header: "| test | reason |", row: "| LedgerTests/total() | == → >= |"
        ),
        wrongTable(
            "a marker it does not have", saying: "the rows differ",
            header: "| test | marker |", row: "| LedgerTests/total() | disabled |"
        ),
        wrongTable(
            "a cause it does not have", saying: "the rows differ",
            header: "| test | cause |", row: "| LedgerTests/total() | helper Tests/LedgerTests/Helpers.swift |"
        ),
        wrongTable(
            "another name at base", saying: "the rows differ",
            header: "| test | test at base |", row: "| LedgerTests/total() | LedgerTests/sum() |"
        ),
        wrongTable(
            "a possible split it does not have", saying: "the rows differ",
            header: "| test | possible split |", row: "| LedgerTests/total() | LedgerTests/sum() |"
        ),
        GlueCase(
            "a flag it does not have", fails: "the change classes are:", saying: "the rows differ",
            steps: loosened + """
                    Then the change classes are:
                      | test                | flags         |
                      | LedgerTests/total() | folded-helper |
                """
        ),
        GlueCase(
            "a flag left out", fails: "the change classes are:", saying: "folded-helper",
            steps: """
                    Given the test file, the same at base and head:
                      \"\"\"swift
                      struct LedgerTests {
                          @Test func total() { check(ledger.total) }
                          func check(_ value: Int) { #expect(value == 3) }
                      }
                      \"\"\"
                    When the tests are classified
                    Then the change classes are:
                      | test                            | flags |
                      | LedgerTests.LedgerTests/total() |       |
                """
        ),
        wrongTable(
            "another test", saying: "LedgerTests/total()",
            header: "| test | class |", row: "| LedgerTests/count() | modified-assertive |"
        ),
        GlueCase(
            "a test left out", fails: "the change classes are:", saying: "dropped",
            steps: testFile("@Test func total() { #expect(ledger.total == 3) }", at: "base")
                + testFile("@Test func count() { #expect(ledger.count == 1) }", at: "head")
                + """
                        When the tests are classified
                        Then the change classes are:
                          | test                | class |
                          | LedgerTests/count() | new   |
                    """
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "Swift that doesn't parse", fails: "the test file at base:", saying: "doesn't parse",
            steps: testFile("@Test func total( { }", at: "base")
        ),
        GlueCase(
            "a file given twice", fails: "the test file at base:", saying: "twice",
            steps: testFile("// One.", at: "base") + testFile("// Two.", at: "base")
        ),
        GlueCase(
            "a file outside the test target", fails: "the file \"Sources/Ledger.swift\" at head:",
            saying: "under Tests/<target>",
            steps: """
                    Given the file "Sources/Ledger.swift" at head:
                      \"""swift
                      struct Ledger {}
                      \"""
                """
        ),
        GlueCase(
            "no file", fails: "the tests are classified", saying: "gives no test file",
            steps: "    When the tests are classified"
        ),
        GlueCase(
            "nothing classified", fails: "the change classes are:", saying: "Nothing was classified yet",
            steps: """
                    Then the change classes are:
                      | test                | class |
                      | LedgerTests/total() | new   |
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

    /// `Given the test file at <revision>:` with one line of `code`.
    private static func testFile(_ code: String, at revision: String) -> String {
        "    Given the test file at \(revision):\n      \"\"\"swift\n      \(code)\n      \"\"\"\n"
    }

    /// A one-row table that is wrong about ``loosened``.
    private static func wrongTable(
        _ description: String, saying message: String, header: String, row: String
    ) -> GlueCase {
        GlueCase(
            description, fails: "the change classes are:", saying: message,
            steps: loosened + "    Then the change classes are:\n      \(header)\n      \(row)"
        )
    }
}
