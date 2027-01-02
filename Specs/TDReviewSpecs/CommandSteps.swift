import Foundation
import Gherkin
import TDReviewCore

/// The steps of Features/command: the built `td-review`, run in a repository with the pull request's files.
enum CommandSteps {
    private static let signals = ["SIGINT": SIGINT, "SIGTERM": SIGTERM, "SIGHUP": SIGHUP]

    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the tests start a process that detaches itself") { world, _ in
            world.command.hasDetachingTests = true
        }
        try registry.define("the command {string} was killed while it {word}") { world, context in
            let words = context.arguments.map(\.text)
            world.command.earlier.append((words[0], TDReviewCommand.Stop(signal: SIGKILL, stage: try stage(words[1]))))
        }
        try registry.define("the command {string} has run") { world, context in
            world.command.earlier.append((context.arguments[0].text, nil))
        }
        try registry.define("TD-Review's folder in the temporary directory is a link to the package") { world, _ in
            world.command.hasLinkedRuns = true
        }
        try registry.define("the command is {string}") { world, context in
            try run(context.arguments[0].text, in: world)
        }
        try registry.define("the command {string} is sent {word} while it {word}") { world, context in
            let words = context.arguments.map(\.text)
            guard let signal = signals[words[1]] else {
                throw StepFailure("\"\(words[1])\" is none of \(signals.keys.sorted().joined(separator: ", ")).")
            }
            try run(words[0], in: world, stop: TDReviewCommand.Stop(signal: signal, stage: try stage(words[2])))
        }
        try definePrinted(in: &registry)
        try defineLeft(in: &registry)
    }

    private static func stage(_ word: String) throws -> StandInSwift.Stage {
        guard let stage = StandInSwift.Stage(rawValue: word) else {
            throw StepFailure("A run can be stopped while it compares, builds or tests, not while it \(word).")
        }
        return stage
    }

    private static func run(_ line: String, in world: SpecWorld, stop: TDReviewCommand.Stop? = nil) throws {
        // The options are in the command's own words, so those of other steps would be ignored.
        try expect(
            try world.config.requireOptionsAlone() == ConfigWorld.Options(), "Write the options in the command itself."
        )
        try expect(try world.run.requireTierAlone() == .two, "Write --tier in the command itself.")
        try world.command.run(
            line, on: world.pullRequest, results: world.results, buildFailed: world.run.buildFailed, stop: stop
        )
    }

    private static func definePrinted(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("it exits with {int}") { world, context in
            let result = try world.command.requireResult()
            try expect(
                String(result.status) == context.arguments[0].text,
                "It exits with \(result.status). Its errors are:\n\(result.errors)"
            )
        }
        try registry.define("it prints the lines:") { world, context in
            try output(of: world).expectLines(try context.docString().content)
        }
        try registry.define("it prints nothing but errors") { world, _ in
            try output(of: world).expectNothing()
        }
        try registry.define("its errors have the lines:") { world, context in
            try PrintedText(what: "Its standard error", text: try world.command.requireResult().errors)
                .expectLines(try context.docString().content)
        }
        try registry.define("it says step by step:") { world, context in
            let errors = try world.command.requireResult().errors.split(separator: "\n")
            let steps = errors.compactMap { $0.wholeMatch(of: /\ *\d+ s {2}(.+)/)?.output.1 }.joined(separator: "\n")
            try expect(
                steps == (try context.docString().content), "The steps it names are:\n\(steps)"
            )
        }
        try registry.define("it mentions {string}") { world, context in
            try everything(of: world).expectMention(of: context.arguments[0].text)
        }
        try registry.define("it does not mention {string}") { world, context in
            try everything(of: world).expectNoMention(of: context.arguments[0].text)
        }
    }

    private static func defineLeft(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the checkout is as it was") { world, _ in
            let changed = try world.command.requireResult().changedFiles
            try expect(changed.isEmpty, "These files are not as they were: \(changed.joined(separator: ", "))")
        }
        try registry.define("nothing it started is still running") { world, _ in
            let count = try world.command.requireResult().stillRunning
            try expect(count == 0, "Processes it started that still run: \(count)")
            try expectStarted(in: world)
        }
        try registry.define("its folder in the temporary directory is gone") { world, _ in
            let folders = try world.command.requireResult().runFolders
            try expect(folders.isEmpty, "Run folders that are still there: \(folders.count)")
            try expectStarted(in: world)
        }
        try registry.define("its folder in the temporary directory is still there") { world, _ in
            let folders = try world.command.requireResult().runFolders
            try expect(folders.count == 1, "Run folders that are still there: \(folders.count)")
        }
        try registry.define("the lock files of its builds are gone") { world, _ in
            let locks = try world.command.requireResult().locks
            try expect(locks.isEmpty, "Lock files that are still there: \(locks.count)")
            try expectStarted(in: world)
        }
    }

    /// A command that stopped before the first build leaves nothing, and says nothing of what a run leaves.
    private static func expectStarted(in world: SpecWorld) throws {
        try expect(try world.command.requireResult().hasStarted, "The command never started a build.")
    }

    private static func output(of world: SpecWorld) throws -> PrintedText {
        PrintedText(what: "Its output", text: try world.command.requireResult().output)
    }

    /// What it prints on standard output and on standard error.
    private static func everything(of world: SpecWorld) throws -> PrintedText {
        let result = try world.command.requireResult()
        return PrintedText(what: "What it prints", text: result.output + result.errors)
    }
}
