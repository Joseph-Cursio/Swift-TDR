import Testing

/// The steps Features/config/which_file adds fail when TD-Review reads another file than the scenario says (E57).
struct ConfigSourceStepsTests {
    private static let read = "    When the configuration is read\n"
    private static let tierOne = file("the .td-review.yml:", "tier: 1")
    /// The pull request changes the file.
    private static let changed = tierOne + file("the .td-review.yml at head:", "tier: 0") + read
    private static let warning = "the PR changes .td-review.yml; TD-Review reads the base commit's (E57), so the "
        + "change applies once it is merged, or now with --config"
    private static let broken = file("the .td-review.yml:", "tier: 9") + read
    private static let message = "`tier` must be a whole number from 0 to 2"

    static let wrongResults: [GlueCase] = [
        wrong(
            "another commit's file", changed, "the setting tier is \"0\", from \".td-review.yml at base 3f1c2ab\"",
            saying: "| tier    | 1 "
        ),
        wrong(
            "a file where there is none", "    Given no .td-review.yml\n" + read,
            "the configuration comes from \".td-review.yml at base 3f1c2ab\"",
            saying: "no .td-review.yml at base 3f1c2ab"
        ),
        wrong(
            "the base commit's file for --config's",
            tierOne + file("an uncommitted ci.yml:", "tier: 0")
                + "    And the command line has --config ci.yml\n" + read,
            "the configuration comes from \".td-review.yml at base 3f1c2ab\"", saying: "ci.yml (--config)"
        ),
        wrong(
            "another commit for --base's",
            tierOne + file("main has since changed the .td-review.yml to:", "tier: 1")
                + "    And the command line has --base main\n" + read,
            "the configuration comes from \".td-review.yml at base 3f1c2ab\"", saying: ".td-review.yml at base 9d04e6b"
        ),
        wrong("a warning there is not", tierOne + read, "TD-Review warns \"\(warning)\"", saying: "actual:   []"),
        wrong(
            "another warning", changed, "TD-Review warns \"the PR changes ci.yml\"", saying: "changes .td-review.yml"
        ),
        GlueCase(
            "one of two warnings left out", fails: "TD-Review gives the warnings:", saying: "on the known-flaky list",
            steps: "    Given no .td-review.yml\n"
                + file("the .td-review.yml at head:", "known_flaky: [LedgerTests/add()]") + read
                + "    Then TD-Review gives the warnings:\n      \"\"\"\n      \(warning)\n      \"\"\"\n"
        ),
        wrong("a warning left out", changed, "TD-Review gives no warning", saying: "changes .td-review.yml"),
        wrong(
            "another file at fault", broken, "TD-Review stops with \"ci.yml (--config), line 1: \(message)\"",
            saying: ".td-review.yml at base 3f1c2ab, line 1"
        ),
        wrong(
            "an error for a file that is accepted", tierOne + read, "TD-Review stops with \"\(message)\"",
            saying: "TD-Review accepts the file"
        ),
        wrong(
            "no warning for a file that is refused", broken, "TD-Review gives no warning",
            saying: "TD-Review refuses the file"
        ),
        wrong(
            "a source for a file that is refused", broken,
            "the configuration comes from \".td-review.yml at base 3f1c2ab\"", saying: "TD-Review refuses the file"
        ),
    ]

    static let badScenarios: [GlueCase] = [
        GlueCase(
            "a file at head, and no word on the base commit's", fails: "the configuration is read",
            saying: "doesn't say what the .td-review.yml is",
            steps: file("the .td-review.yml at head:", "tier: 1") + read
        ),
        GlueCase(
            "a run judged, and no word on the base commit's", fails: "the run is judged",
            saying: "doesn't say what the .td-review.yml is",
            steps: file("the .td-review.yml at head:", "known_flaky: [LedgerTests/add()]")
                + "    When the run is judged"
        ),
        GlueCase(
            "two files at head", fails: "no .td-review.yml at head", saying: "says twice",
            steps: file("the .td-review.yml at head:", "tier: 1") + "    And no .td-review.yml at head"
        ),
        GlueCase(
            "two changes on main", fails: "main has since changed the .td-review.yml to:", saying: "says twice",
            steps: file("main has since changed the .td-review.yml to:", "tier: 1")
                + file("main has since changed the .td-review.yml to:", "tier: 1")
        ),
        GlueCase(
            "two uncommitted files of one name", fails: "an uncommitted ci.yml:", saying: "says twice",
            steps: file("an uncommitted ci.yml:", "tier: 1") + file("an uncommitted ci.yml:", "tier: 1")
        ),
        GlueCase(
            "an uncommitted file elsewhere", fails: "an uncommitted ../ci.yml:", saying: "is no file name",
            steps: file("an uncommitted ../ci.yml:", "tier: 1")
        ),
        GlueCase(
            "a base there is not", fails: "the command line has --base v1.2", saying: "is none of",
            steps: "    Given the command line has --base v1.2"
        ),
        GlueCase(
            "a package at the root", fails: package("."), saying: "is the repository root",
            steps: file(package("."), "tier: 1")
        ),
        GlueCase(
            "two package directories", fails: package("B"), saying: "says twice",
            steps: file(package("A"), "tier: 1") + file(package("B"), "tier: 1")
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

    private static func wrong(_ what: String, _ steps: String, _ then: String, saying message: String) -> GlueCase {
        GlueCase(what, fails: then, saying: message, steps: steps + "    Then " + then)
    }

    private static func package(_ directory: String) -> String {
        "the package is in \(directory), and the repository root has its own .td-review.yml:"
    }

    /// A step with a file's text.
    private static func file(_ step: String, _ yaml: String) -> String {
        "    Given \(step)\n      \"\"\"yaml\n      \(yaml)\n      \"\"\"\n"
    }
}
