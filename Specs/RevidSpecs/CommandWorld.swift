import Gherkin
import RevidCore

/// The built `revid` command, typed in the package's folder of a scenario's repository, and what it left.
struct CommandWorld {
    /// Each run of the tests starts a process that leaves its session, as a server does that puts itself in the
    /// background.
    var hasDetachingTests = false
    /// Variables of the shell the command is typed in, by name.
    var variables: [String: String] = [:]
    private var result: CommandResult?

    /// `When the command is ...`, or with `stop` `When the command ... is sent ... while it ...`.
    mutating func run(
        _ line: String,
        on files: PullRequestFiles,
        results: GivenResults,
        buildFailed: Set<Revision>,
        stop: RevidCommand.Stop? = nil
    ) throws {
        let part = StandInSwift.Part(
            results: results, buildFailed: buildFailed, waitsIn: stop?.stage, detaches: hasDetachingTests
        )
        result = try PullRequestRepository.with(files) { repository in
            try RevidCommand(line, in: repository, part: part, variables: variables).run(stop: stop)
        }
    }

    func requireResult() throws -> CommandResult {
        guard let result else { throw StepFailure("No command was run yet: a When step comes before this.") }
        return result
    }
}
