import Gherkin
import TDReviewCore

/// The steps of Features/command/what_the_code_can_see: variables of the shell `td-review` is run in, and which of them
/// reach the builds and the tests it starts.
enum EnvironmentSteps {
    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the shell has the variable {word} with the value {string}") { world, context in
            let words = context.arguments.map(\.text)
            try expect(world.command.variables[words[0]] == nil, "The scenario gives \(words[0]) twice.")
            world.command.variables[words[0]] = words[1]
        }
        try registry.define("the builds and the tests get {word}") { world, context in
            let name = context.arguments[0].text
            for (stage, processes) in try stages(of: world) {
                let count = processes.count { !$0.contains(name) }
                try expect(count == 0, "\(name) is unset where it \(stage.rawValue): \(count) of \(processes.count).")
            }
        }
        try registry.define("neither the builds nor the tests get {word}") { world, context in
            let name = context.arguments[0].text
            // Otherwise a slip in the name would pass.
            try expect(world.command.variables[name] != nil, "The scenario's shell has no variable \(name).")
            for (stage, processes) in try stages(of: world) {
                let count = processes.count { $0.contains(name) }
                try expect(count == 0, "\(name) is set where it \(stage.rawValue): \(count) of \(processes.count).")
            }
        }
    }

    /// The names of the variables each build and each run of the tests had. There is one of each at least, or the
    /// command never got that far and a step about them would pass for nothing.
    private static func stages(of world: SpecWorld) throws -> [(StandInSwift.Stage, [Set<String>])] {
        let variables = try world.command.requireResult().variables
        return try [StandInSwift.Stage.builds, .tests].map { stage in
            guard let processes = variables[stage] else {
                throw StepFailure("The command started nothing that \(stage.rawValue).")
            }
            return (stage, processes)
        }
    }
}
