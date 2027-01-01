import Gherkin
import GherkinTesting
import TDReviewCore
import Testing

/// Every rule of the table (§7.7) is the primary finding of some scenario, or a finding about its run, or is listed
/// as having none yet.
struct RuleCoverageTests {
    /// The rules no feature shows yet. A new feature takes its rules off, and the test fails until it does,
    /// so the list can't go stale.
    static let rulesWithoutAScenario: Set<RuleID> = [
        // They need coverage, so M1 has them off.
        .c1a, .c1b, .c05,
        // No combination of cells reaches Z1 today (docs/rules.md).
        .z01,
    ]

    /// The rules a scenario judges a row to have as its primary finding, or a run to have. A scenario that only picks
    /// between two named rules (FI-1) shows nothing of when they match, so it doesn't count, and neither does `@wip`.
    static func shown() throws -> Set<RuleID> {
        try shownByRows().union(shownByRuns())
    }

    private static func shownByRows() throws -> Set<RuleID> {
        let primary = try CucumberExpression("the primary finding is {word} at level {word}")
        let judged = FeatureFiles.shared.scenarios.filter { scenario in
            !scenario.isWorkInProgress && scenario.pickle.steps.contains { $0.text == "the row is judged" }
        }
        return Set(judged.flatMap(\.pickle.steps).compactMap { step in
            primary.match(step.text).flatMap { RuleID(rawValue: $0[0].text) }
        })
    }

    private static func shownByRuns() throws -> Set<RuleID> {
        let judged = FeatureFiles.shared.scenarios.filter { scenario in
            !scenario.isWorkInProgress && scenario.pickle.steps.contains { $0.text == RunSteps.judged }
        }
        let tables = judged.flatMap(\.pickle.steps).filter { $0.text == RunSteps.findings }.compactMap(\.dataTable)
        return Set(try tables.flatMap { try $0.hashes() }.compactMap { $0["rule"].flatMap(RuleID.init) })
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
