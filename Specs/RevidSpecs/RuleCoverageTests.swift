import Gherkin
import GherkinTesting
import RevidCore
import Testing

/// Every rule of the table (§7.7) is the primary finding of some scenario, or is listed as having none yet.
struct RuleCoverageTests {
    /// The rules no feature shows yet. A new feature takes its rules off, and the test fails until it does,
    /// so the list can't go stale.
    static let rulesWithoutAScenario: Set<RuleID> = [
        // The X rules judge a dropped or silenced test. They are not written yet, and need no new step except for
        // X1r and X3's raise, which read the links between tests and changes (WL-1).
        .x01, .x1r, .x02, .x03, .x04, .x05,
        // C1a to C4 and CR1 judge the run or a hunk, not one test's row. C5 judges a row, but it needs coverage, as
        // C1a and C1b do, so M1 has the three off.
        .c1a, .c1b, .c02, .c03, .c04, .c05, .cr1,
        // No combination of cells reaches Z1 today (docs/rules.md).
        .z01,
    ]

    /// The rules a scenario judges a row to have as its primary finding. A scenario that only picks between
    /// two named rules (FI-1) shows nothing of when they match, so it doesn't count, and neither does `@wip`.
    static func shown() throws -> Set<RuleID> {
        let primary = try CucumberExpression("the primary finding is {word} at level {word}")
        let judged = FeatureFiles.shared.scenarios.filter { scenario in
            !scenario.isWorkInProgress && scenario.pickle.steps.contains { $0.text == "the row is judged" }
        }
        return Set(judged.flatMap(\.pickle.steps).compactMap { step in
            primary.match(step.text).flatMap { RuleID(rawValue: $0[0].text) }
        })
    }

    @Test("Every rule has a scenario, or is listed as having none", arguments: RuleID.tableRules)
    func everyRuleHasAScenario(_ rule: RuleID) throws {
        let isShown = try Self.shown().contains(rule)
        #expect(
            isShown != Self.rulesWithoutAScenario.contains(rule),
            isShown
                ? "A scenario shows \(rule.rawValue), so take it off rulesWithoutAScenario."
                : "No scenario shows \(rule.rawValue). Write one, or put it in rulesWithoutAScenario."
        )
    }
}
