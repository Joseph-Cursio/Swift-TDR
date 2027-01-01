import Foundation
import Gherkin
import TDReviewCore

/// The built `td-review` command, typed in the package's folder of a scenario's repository, and what it left.
struct CommandWorld {
    /// Each run of the tests starts a process that leaves its session, as a server does that puts itself in the
    /// background.
    var hasDetachingTests = false
    /// Variables of the shell the command is typed in, by name.
    var variables: [String: String] = [:]
    /// What was typed before the command, in the same folder, and when it was killed, if it was.
    var earlier: [(line: String, stop: TDReviewCommand.Stop?)] = []
    /// The folder for the runs' folders is a link to another one.
    var hasLinkedRuns = false
    private var result: CommandResult?

    /// `When the command is ...`, or with `stop` `When the command ... is sent ... while it ...`.
    mutating func run(
        _ line: String,
        on files: PullRequestFiles,
        results: GivenResults,
        buildFailed: Set<Revision>,
        stop: TDReviewCommand.Stop? = nil
    ) throws {
        let detaches = hasDetachingTests
        func command(_ line: String, in repository: PullRequestRepository, waitsIn stage: StandInSwift.Stage?) throws
            -> TDReviewCommand {
            let part = StandInSwift.Part(
                results: results, buildFailed: buildFailed, waitsIn: stage, detaches: detaches
            )
            return try TDReviewCommand(line, in: repository, part: part, variables: variables)
        }
        result = try PullRequestRepository.with(files) { repository in
            if hasLinkedRuns {
                try FileManager.default.createSymbolicLink(
                    at: repository.folder.appendingPathComponent("td-review-arms"),
                    withDestinationURL: repository.package
                )
            }
            for before in earlier {
                _ = try command(before.line, in: repository, waitsIn: before.stop?.stage)
                    .run(stop: before.stop, leaves: true)
            }
            return try command(line, in: repository, waitsIn: stop?.stage).run(stop: stop)
        }
    }

    func requireResult() throws -> CommandResult {
        guard let result else { throw StepFailure("No command was run yet: a When step comes before this.") }
        return result
    }
}
