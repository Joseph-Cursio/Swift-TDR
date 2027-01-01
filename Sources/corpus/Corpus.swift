import ArgumentParser
import Foundation
import TDReviewCore

/// `corpus`: M0's random-sample arm (§13.3, §16): the frame, seeded draws, static screens,
/// buildability and run sheets (E107). One file per subcommand; every refusal, missing input, git or
/// host error exits 2, a replay whose bytes differ exits 1, and a fetch that could not get everything exits 3
/// after fetching the rest.
@main
struct Corpus: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "corpus",
        abstract: "Draw M0's random sample of merged SwiftPM pull requests and write its run sheets.",
        version: "0.1.0-dev",
        subcommands: [
            FrameCommand.self, DrawCommand.self, FetchCommand.self, ScreenCommand.self, BuildCommand.self,
            SheetCommand.self, LedgerCommand.self,
        ]
    )

    /// RP-8's mapping, as `td-review` has it: usage and validation errors exit 2
    /// (``ExitStatus/usageOrConfigError``), not ArgumentParser's 64; `--help` and `--version` exit 0,
    /// and an explicit `ExitCode` thrown by a command is kept.
    static func main() {
        do {
            var command = try parseAsRoot()
            try command.run()
        } catch {
            if exitCode(for: error).rawValue == ExitCode.validationFailure.rawValue {
                FileHandle.standardError.write(Data((fullMessage(for: error) + "\n").utf8))
                Foundation.exit(ExitStatus.usageOrConfigError.rawValue)
            }
            exit(withError: error)
        }
    }
}
