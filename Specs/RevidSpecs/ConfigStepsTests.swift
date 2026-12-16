import Testing

/// The steps of Features/config fail on a configuration that is not what the scenario says.
struct ConfigStepsTests {
    private static let tierOne = given("tier: 1") + "    When the configuration is read\n"
    private static let badTier = given("tier: 9") + "    When the configuration is read\n"
    private static let reserved = given("pinned: {TZ: UTC}") + "    When the configuration is read\n"
    private static let badTierMessage = "`tier` must be a whole number from 0 to 2"

    static let wrongResults: [GlueCase] = [
        GlueCase(
            "another value", fails: "the setting tier is \"2\", from \".revid.yml at base 3f1c2ab\"",
            saying: "| tier    | 1 ",
            steps: tierOne + "    Then the setting tier is \"2\", from \".revid.yml at base 3f1c2ab\""
        ),
        GlueCase(
            "another source", fails: "the setting tier is \"1\", from \"profile default\"",
            saying: ".revid.yml at base 3f1c2ab",
            steps: tierOne + "    Then the setting tier is \"1\", from \"profile default\""
        ),
        GlueCase(
            "a setting there is not", fails: "the setting tiers is \"1\", from \"profile default\"",
            saying: "The setting",
            steps: tierOne + "    Then the setting tiers is \"1\", from \"profile default\""
        ),
        GlueCase(
            "settings left out", fails: "the settings are:", saying: "known_flaky",
            steps: tierOne + """
                    Then the settings are:
                      | setting | value |
                      | tier    | 1     |
                """
        ),
        GlueCase(
            "one wrong value among every setting", fails: "the settings are:", saying: "the rows differ",
            steps: tierOne + settings(tier: "2", from: ".revid.yml at base 3f1c2ab")
        ),
        GlueCase(
            "one wrong source among every setting", fails: "the settings are:", saying: "the rows differ",
            steps: tierOne + settings(tier: "1", from: "profile default")
        ),
        GlueCase(
            "another line", fails: "revid refuses it at line 2: \"\(badTierMessage)\"", saying: "| 1    |",
            steps: badTier + "    Then revid refuses it at line 2: \"\(badTierMessage)\""
        ),
        GlueCase(
            "another message", fails: "revid refuses it at line 1: \"`tier` is too high\"", saying: badTierMessage,
            steps: badTier + "    Then revid refuses it at line 1: \"`tier` is too high\""
        ),
        GlueCase(
            "a line where the error has none", fails: "revid refuses it at line 1: \"x\"", saying: "| no line |",
            steps: reserved + "    Then revid refuses it at line 1: \"x\""
        ),
        GlueCase(
            "no line where the error has one", fails: "revid refuses it, naming no line: \"\(badTierMessage)\"",
            saying: "| 1       |",
            steps: badTier + "    Then revid refuses it, naming no line: \"\(badTierMessage)\""
        ),
        GlueCase(
            "another message where the error has no line", fails: "revid refuses it, naming no line: \"x\"",
            saying: "`pinned` cannot set TZ",
            steps: reserved + "    Then revid refuses it, naming no line: \"x\""
        ),
        GlueCase(
            "an error for a file that is accepted", fails: "revid refuses it at line 1: \"x\"",
            saying: "revid accepts the file",
            steps: tierOne + "    Then revid refuses it at line 1: \"x\""
        ),
        GlueCase(
            "a setting for a file that is refused", fails: "the setting tier is \"9\", from \"profile default\"",
            saying: "revid refuses the file",
            steps: badTier + "    Then the setting tier is \"9\", from \"profile default\""
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "no word on the file", fails: "the configuration is read", saying: "doesn't say what the .revid.yml is",
            steps: "    When the configuration is read"
        ),
        GlueCase(
            "two files", fails: "no .revid.yml", saying: "says twice",
            steps: given("tier: 1") + "    And no .revid.yml"
        ),
        GlueCase(
            "an option there is not", fails: "the command line has --level 1", saying: "is none of",
            steps: "    Given the command line has --level 1"
        ),
        GlueCase(
            "an option that is no number", fails: "the command line has --tier two", saying: "is none of",
            steps: "    Given the command line has --tier two"
        ),
        GlueCase(
            "a tier revid refuses", fails: "the command line has --tier 9", saying: "is none of",
            steps: "    Given the command line has --tier 9"
        ),
        GlueCase(
            "no repeats", fails: "the command line has --repeat 0", saying: "is none of",
            steps: "    Given the command line has --repeat 0"
        ),
        GlueCase(
            "a watchdog that never waits", fails: "the command line has --watchdog 0", saying: "is none of",
            steps: "    Given the command line has --watchdog 0"
        ),
        GlueCase(
            "nothing read", fails: "the settings are:", saying: "wasn't read yet",
            steps: """
                    Then the settings are:
                      | setting | value |
                      | tier    | 2     |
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

    /// Every setting of a file that sets only the tier, with the tier's value and source as given.
    private static func settings(tier: String, from source: String) -> String {
        """
                Then the settings are:
                  | setting      | value   | source          |
                  | known_flaky  | none    | profile default |
                  | pinned       | none    | profile default |
                  | repeat       | 3       | profile default |
                  | snapshots    | none    | profile default |
                  | test_support | none    | profile default |
                  | tier         | \(tier) | \(source)       |
                  | watchdog     | 120     | profile default |
            """
    }

    private static func given(_ yaml: String) -> String {
        "    Given the .revid.yml:\n      \"\"\"yaml\n      \(yaml)\n      \"\"\"\n"
    }
}
