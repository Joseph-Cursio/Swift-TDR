import Gherkin
import GherkinTesting
import Testing

/// Runs every scenario in Specs/Features against TD-Review, each as a test case of its own.
@Suite("Specs: every scenario in Specs/Features")
struct FeatureSpecs {
    /// A file that doesn't parse would otherwise run none of its scenarios, and read as passing.
    @Test("Every feature file parses")
    func everyFeatureFileParses() {
        FeatureFiles.shared.recordErrors()
    }

    /// One scenario. A `@wip` one is expected not to pass yet, and fails once it does, so the tag
    /// comes off.
    @Test("Scenario", arguments: FeatureFiles.shared.scenarios)
    func scenario(_ scenario: FeatureScenario) async throws {
        let runner = ScenarioRunner(registry: try SpecSteps.registry()) { SpecWorld() }
        scenario.record(
            await runner.run(scenario.pickle),
            addStepsTo: "the step files in Specs/TDReviewSpecs, and the phrase to Specs/STEPS.md"
        )
    }
}
