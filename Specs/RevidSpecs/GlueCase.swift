import Gherkin
import GherkinTesting
import Testing

/// A scenario that says something false, and the step that must fail on it. The features only show that
/// true scenarios pass, so a step that stopped checking would go unnoticed without these.
struct GlueCase: Sendable, CustomTestStringConvertible {
    /// What the scenario gets wrong.
    let testDescription: String
    /// The scenario's steps.
    let steps: String
    /// The text of the step that fails, without its keyword.
    let failingStep: String
    /// Part of what the failure says.
    let message: String

    init(_ testDescription: String, fails failingStep: String, saying message: String, steps: String) {
        self.testDescription = testDescription
        self.steps = steps
        self.failingStep = failingStep
        self.message = message
    }

    /// Runs the scenario and records an issue unless ``failingStep`` is the step that fails, for the reason given.
    func expectFailure() async throws {
        let source = "Feature: F\n  Scenario: S\n" + steps + "\n"
        let pickle = try #require(PickleCompiler.compile(GherkinParser.parse(source, uri: "glue.feature")).first)
        let runner = ScenarioRunner(registry: try SpecSteps.registry()) { SpecWorld() }
        let result = await runner.run(pickle)
        let failure = try #require(result.failure, "Every step passed.")
        #expect(failure.step.text == failingStep)
        guard case let .failed(reason) = failure.status else {
            Issue.record("The step did not fail, it is \(failure.status).")
            return
        }
        #expect(reason.contains(message), "\(reason)")
    }
}
