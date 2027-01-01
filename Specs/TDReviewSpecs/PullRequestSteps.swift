import Gherkin
import TDReviewCore

/// The steps that give a pull request its own files, and its tests their results, for Features/report and
/// Features/command.
enum PullRequestSteps {
    static func define(in registry: inout StepRegistry<SpecWorld>) throws {
        try defineCommits(in: &registry)
        try defineCheckout(in: &registry)
        try defineResults(in: &registry)
    }

    private static func defineCommits(in registry: inout StepRegistry<SpecWorld>) throws {
        for revision in Revision.allCases {
            try registry.define("{word} at \(revision.rawValue) is:") { world, context in
                let path = context.arguments[0].text
                try world.pullRequest.write(try context.docString().content, to: path, at: revision)
            }
        }
        try registry.define("{word}, the same at base and head, is:") { world, context in
            for revision in Revision.allCases {
                let path = context.arguments[0].text
                try world.pullRequest.write(try context.docString().content, to: path, at: revision)
            }
        }
        try registry.define("{word} on main is now:") { world, context in
            try world.pullRequest.writeOnMain(try context.docString().content, to: context.arguments[0].text)
        }
        try registry.define("the package is in {word}") { world, context in
            try world.pullRequest.setPackage(context.arguments[0].text)
        }
    }

    private static func defineCheckout(in registry: inout StepRegistry<SpecWorld>) throws {
        let states: [(String, PullRequestFiles.CheckoutState)] = [
            ("an edited", .edited), ("a staged", .staged), ("an untracked", .untracked),
        ]
        for (name, state) in states {
            try registry.define("the checkout has \(name) {word}:") { world, context in
                let path = context.arguments[0].text
                try world.pullRequest.leave(try context.docString().content, at: path, as: state)
            }
        }
        try registry.define("the main branch is called {word}") { world, context in
            world.pullRequest.setMainBranch(context.arguments[0].text)
        }
        try registry.define("the checkout is a clone with one commit only") { world, _ in
            try world.pullRequest.setOrigin(.shallowClone)
        }
        try registry.define(
            "origin is a fork that is behind, and the branch was made from upstream's main"
        ) { world, _ in
            try world.pullRequest.setOrigin(.staleFork)
        }
    }

    private static func defineResults(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the tests give:") { world, context in
            try world.results.setCells(try context.dataTable())
        }
        try registry.define("the failures are:") { world, context in
            try world.results.setFailures(try context.dataTable())
        }
    }
}
