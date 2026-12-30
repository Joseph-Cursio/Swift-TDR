import Gherkin

/// The steps the features in Specs/Features use, exactly those Specs/STEPS.md lists, which
/// `VocabularyTests` checks. A new phrase goes in both.
enum SpecSteps {
    static func registry() throws -> StepRegistry<SpecWorld> {
        var registry = StepRegistry<SpecWorld>()
        try RowSteps.define(in: &registry)
        try RunSteps.define(in: &registry)
        try ConfigSteps.define(in: &registry)
        try ClassificationSteps.define(in: &registry)
        try PullRequestSteps.define(in: &registry)
        try ReportSteps.define(in: &registry)
        try CommandSteps.define(in: &registry)
        try EnvironmentSteps.define(in: &registry)
        return registry
    }
}
