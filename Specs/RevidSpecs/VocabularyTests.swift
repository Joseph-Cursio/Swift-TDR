import Gherkin
import GherkinTesting
import Testing

/// Specs/STEPS.md lists exactly the steps that are defined, every one is used, every Then is known to fail, and
/// no scenario says something that nothing checks.
struct VocabularyTests {
    @Test("STEPS.md and the step definitions have the same phrases")
    func stepsDocument() throws {
        let listed = try StepVocabulary.read().phrases.values.flatMap(\.self)
        let defined = try SpecSteps.registry().definitions.map(\.expression.source)
        #expect(listed.sorted() == defined.sorted())
    }

    @Test("A feature uses every step")
    func everyStepIsUsed() throws {
        let steps = FeatureFiles.shared.scenarios.flatMap(\.pickle.steps)
        for definition in try SpecSteps.registry().definitions {
            let isUsed = steps.contains { definition.expression.match($0.text) != nil }
            #expect(isUsed, "No feature uses \"\(definition.expression)\".")
        }
    }

    @Test("Every Then has a wrong result it fails on")
    func everyThenCanFail() throws {
        let thens = try #require(try StepVocabulary.read().phrases["Then"])
        let wrong = RowStepsTests.wrongResults + RunStepsTests.wrongResults + RepeatStepsTests.wrongResults
            + KnownFlakyStepsTests.wrongResults + ReportedTestStepsTests.wrongResults + ConfigStepsTests.wrongResults
            + ConfigSourceStepsTests.wrongResults + ClassificationStepsTests.wrongResults
            + ReportStepsTests.wrongResults + CommandStepsTests.wrongResults
            + EnvironmentStepsTests.wrongResults
        for phrase in thens {
            let expression = try CucumberExpression(phrase)
            let isCovered = wrong.contains { expression.match($0.failingStep) != nil }
            #expect(isCovered, "No wrong result is tried on \"\(phrase)\".")
        }
    }

    @Test("Every scenario has a Then", arguments: FeatureFiles.shared.scenarios)
    func everyScenarioChecksSomething(_ scenario: FeatureScenario) throws {
        let thens = try #require(try StepVocabulary.read().phrases["Then"]).map { try CucumberExpression($0) }
        let hasThen = scenario.pickle.steps.contains { step in thens.contains { $0.match(step.text) != nil } }
        #expect(hasThen, "The scenario checks nothing.")
    }

    /// A step that takes no table or doc string ignores one, so its rows would be read and never checked.
    @Test("Only a phrase that ends in a colon has a table or doc string", arguments: FeatureFiles.shared.scenarios)
    func noArgumentIsIgnored(_ scenario: FeatureScenario) throws {
        let phrases = try SpecSteps.registry().definitions.map(\.expression)
        for step in scenario.pickle.steps {
            let phrase = try #require(phrases.first { $0.match(step.text) != nil })
            #expect(
                phrase.source.hasSuffix(":") == (step.argument != nil),
                "\"\(step.text)\" has a table or doc string it ignores, or lacks the one it needs."
            )
        }
    }
}
