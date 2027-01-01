import Gherkin
import TDReviewCore

/// The steps of Features/report: a pull request judged by its own files, and what TD-Review writes about it.
enum ReportSteps {
    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the pull request is judged") { world, _ in
            try expect(
                !world.command.hasDetachingTests && world.command.variables.isEmpty,
                "Nothing runs here, so leave out the shell's variables and the process that detaches itself."
            )
            try world.review.judge(world.pullRequest, results: world.results, config: world.config, run: world.run)
        }
        try defineTiming(in: &registry)
        try registry.define("the report shows where to look:") { world, context in
            let shown = try world.review.whereToLook().map { [$0] }
            let expected = try context.docString().content.split(separator: "\n", omittingEmptySubsequences: false)
            try expectEqual(rows: shown, expected.map { [String($0)] }, what: "Where to look", header: ["line"])
        }
        try defineParts(in: &registry)
    }

    private static func defineTiming(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the arms took, in seconds:") { world, context in
            try world.timing.setArms(try context.dataTable())
        }
        try registry.define("the whole run took {int} seconds") { world, context in
            try world.timing.setTotal(try number(context.arguments[0]))
        }
        try registry.define("the whole run took {int} seconds, {int} of them asleep") { world, context in
            try world.timing.setTotal(
                try number(context.arguments[0]), asleep: try number(context.arguments[1])
            )
        }
        try registry.define("the time is written down") { world, _ in
            try world.timing.write()
        }
    }

    private static func defineParts(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the {word} has the lines:") { world, context in
            let name = context.arguments[0].text
            try PrintedText(what: "The \(name)", text: try text(of: name, in: world))
                .expectLines(try context.docString().content)
        }
        try registry.define("the {word} mentions {string}") { world, context in
            let name = context.arguments[0].text
            try PrintedText(what: "The \(name)", text: try text(of: name, in: world))
                .expectMention(of: context.arguments[1].text)
        }
        try registry.define("the {word} does not mention {string}") { world, context in
            let name = context.arguments[0].text
            var text = try text(of: name, in: world)
            if name == ReviewWorld.Part.report.rawValue {
                // `--all` lists the tests the report leaves out.
                text += try world.review.fullReport()
            }
            try PrintedText(what: "The \(name)", text: text).expectNoMention(of: context.arguments[1].text)
        }
        try registry.define("in the {word}, {string} comes before {string}") { world, context in
            let words = context.arguments.map(\.text)
            try PrintedText(what: "The \(words[0])", text: try text(of: words[0], in: world))
                .expect(words[1], before: words[2])
        }
        try registry.define("the comment has no {string} outside code") { world, context in
            let comment = try world.review.text(of: .comment)
            // Code is in a fence, between backticks or in a <code> element. GitHub shows it as it is.
            let plain = comment.replacing(/(?s)```.*?```/, with: "").replacing(/`[^`\n]*`/, with: "")
                .replacing(/<code>.*?<\/code>/, with: "")
            try PrintedText(what: "Outside code, the comment", text: plain)
                .expectNoMention(of: context.arguments[0].text)
        }
    }

    /// The part of the report that a step names.
    private static func text(of name: String, in world: SpecWorld) throws -> String {
        guard let part = ReviewWorld.Part(rawValue: name) else {
            let known = ReviewWorld.Part.allCases.map(\.rawValue).joined(separator: ", ")
            throw StepFailure("\"\(name)\" is no part of the report. The parts are \(known).")
        }
        if part == .timing, let timing = world.timing.text {
            return timing
        }
        return try world.review.text(of: part)
    }

    private static func number(_ argument: ParameterValue) throws -> Int {
        guard let number = Int(argument.text) else { throw StepFailure("\"\(argument.text)\" is no whole number.") }
        return number
    }
}
