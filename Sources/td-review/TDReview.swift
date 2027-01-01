import ArgumentParser
import Foundation
import TDReviewCore

@main
struct TDReview: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "td-review",
        abstract: """
            Test-Driven Review: what behaviour moved between old and new code, \
            and how far the tests can be trusted.
            """,
        version: "0.1.0-dev",
        subcommands: [
            InventoryCommand.self, ClassifyCommand.self, PRCommand.self, ConfigCommand.self, RulesCommand.self,
            SchemaCommand.self, CleanCommand.self, LocaleProbeCommand.self,
        ]
    )

    /// RP-8: usage and validation errors exit 2 (``ExitStatus/usageOrConfigError``), not
    /// ArgumentParser's 64; `--help` and `--version` still exit 0, and an explicit
    /// `ExitCode` thrown by a command is kept (findings 15, 31).
    static func main() {
        do {
            var command = try parseAsRoot()
            try command.run()
        } catch {
            if exitCode(for: error).rawValue == ExitCode.validationFailure.rawValue {
                let message = PullRequestAdvice.added(
                    to: fullMessage(for: error), arguments: Array(CommandLine.arguments.dropFirst())
                )
                FileHandle.standardError.write(Data((message + "\n").utf8))
                Foundation.exit(ExitStatus.usageOrConfigError.rawValue)
            }
            exit(withError: error)
        }
    }
}
