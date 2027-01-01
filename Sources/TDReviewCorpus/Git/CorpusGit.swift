import Foundation
import TDReviewCore

/// The git commands of `corpus fetch` and `corpus screen`, in the corpus clones (never in the TD-Review
/// repository): clone, fetch, history queries and gitlinks. `GitRepository` stays read-only
/// (NFR-4), so the writing commands live here.
///
/// Every call runs `/usr/bin/env git` with ``pinnedConfiguration`` (no fsmonitor, no hooks, no askpass
/// program, no credential helper, only the https transport) and a pinned environment: the C locale,
/// no prompts (`GIT_TERMINAL_PROMPT=0`, ssh in batch mode and `SSH_ASKPASS_REQUIRE=never`, so a
/// missing or private repository fails instead of asking for credentials or a host key), only https
/// (`GIT_ALLOW_PROTOCOL`, which overrides every `protocol.*` setting, so a `.gitmodules` URL naming a
/// local path, `ext::` or another remote helper is refused), no pager, no replace refs, the user's
/// global and system configuration ignored (`GIT_CONFIG_GLOBAL=/dev/null`, `GIT_CONFIG_NOSYSTEM=1`, so
/// a `url.<base>.insteadOf`, `http.proxy` or `diff.algorithm` there changes nothing; a proxy comes from
/// the standard `https_proxy` variables, which curl reads), and none of the variables that would point
/// git at another repository, prompt, inject configuration, or change discovery, history, pathspec
/// matching or TLS verification.
public struct CorpusGit: Sendable {
    /// Variables that would redirect git away from the `-C` directory.
    static let redirectingVariables = [
        "GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_OBJECT_DIRECTORY",
        "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_PREFIX",
    ]
    /// Variables that would run a prompt program or inject configuration a parent process chose.
    static let configuringVariables = [
        "GIT_ASKPASS", "SSH_ASKPASS", "GIT_SSH", "GIT_CONFIG_PARAMETERS", "GIT_CONFIG_COUNT", "GIT_CONFIG_GLOBAL",
        "GIT_CONFIG_SYSTEM", "GIT_CONFIG_NOSYSTEM", "GIT_CONFIG",
    ]
    /// Variables that would change repository discovery (the work-tree refusal's `rev-parse`), the
    /// history git reads (grafts, replace refs), how a pathspec matches (`FuzzTargetScan`'s `*.swift`)
    /// or TLS verification, or install templates.
    static let alteringVariables = [
        "GIT_CEILING_DIRECTORIES", "GIT_DISCOVERY_ACROSS_FILESYSTEM", "GIT_SHALLOW_FILE", "GIT_REPLACE_REF_BASE",
        "GIT_NO_REPLACE_OBJECTS", "GIT_SSL_NO_VERIFY", "GIT_TEMPLATE_DIR", "GIT_LITERAL_PATHSPECS",
        "GIT_GLOB_PATHSPECS", "GIT_NOGLOB_PATHSPECS", "GIT_ICASE_PATHSPECS",
    ]
    /// Prefixes of the numbered `GIT_CONFIG_KEY_<n>` / `GIT_CONFIG_VALUE_<n>` variables.
    static let configuringPrefixes = ["GIT_CONFIG_KEY_", "GIT_CONFIG_VALUE_"]
    /// The pinned environment.
    static let pinnedEnvironment = [
        "GIT_ALLOW_PROTOCOL": "https", "GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1",
        "GIT_NO_REPLACE_OBJECTS": "1", "GIT_OPTIONAL_LOCKS": "0", "GIT_PAGER": "cat",
        "GIT_SSH_COMMAND": "ssh -o BatchMode=yes", "GIT_TERMINAL_PROMPT": "0", "LC_ALL": "C",
        "SSH_ASKPASS_REQUIRE": "never",
    ]
    /// Configuration every call carries: no fsmonitor program and no hooks, which a clone of a
    /// third-party repository must never run; no askpass program and no credential helper; only the https
    /// transport (a second layer under `GIT_ALLOW_PROTOCOL`); and no fetch that follows submodules by itself,
    /// whose failure would read as the superproject's (``SubmoduleFetcher`` fetches them).
    static let pinnedConfiguration = [
        "core.fsmonitor=false", "core.hooksPath=/dev/null", "core.askPass=", "credential.helper=",
        "protocol.allow=never", "protocol.https.allow=always", "fetch.recurseSubmodules=false",
    ]

    /// The runner production uses: `Process`, without the removed variables.
    static let processRunner = ProcessCommandRunner(
        removedVariables: redirectingVariables + configuringVariables + alteringVariables,
        removedPrefixes: configuringPrefixes
    )

    let runner: any CommandRunner & Sendable
    let configuration: [String]
    let environment: [String: String]
    /// Waits the given seconds between two tries of a remote command.
    let pause: @Sendable (Int) -> Void

    /// The corpus's git, on `Process`.
    public init() {
        self.init(extraConfiguration: [], extraEnvironment: [:])
    }

    /// A git with `extraConfiguration` (`name=value`) and `extraEnvironment` on top of the pinned
    /// ones, run through `runner`, waiting with `pause` between tries; the tests use it to allow local
    /// submodules and to make remote commands fail.
    init(
        extraConfiguration: [String],
        extraEnvironment: [String: String],
        runner: any CommandRunner & Sendable = processRunner,
        pause: @escaping @Sendable (Int) -> Void = { Thread.sleep(forTimeInterval: TimeInterval($0)) }
    ) {
        self.runner = runner
        self.pause = pause
        configuration = Self.pinnedConfiguration + extraConfiguration
        environment = Self.pinnedEnvironment.merging(extraEnvironment) { _, new in new }
    }

    /// The URL schemes git may fetch over: `GIT_ALLOW_PROTOCOL`'s list.
    var allowedSchemes: Set<String> {
        Set((environment["GIT_ALLOW_PROTOCOL"] ?? "").split(separator: ":").map(String.init))
    }

    /// Runs `git <arguments>` in `directory` (no `-C` when nil) and returns its output whatever
    /// the exit status.
    func run(_ arguments: [String], in directory: String?, input: Data? = nil) throws -> CommandOutput {
        let options = configuration.flatMap { ["-c", $0] }
        let location = directory.map { ["-C", $0] } ?? []
        return try runner.run(["git"] + options + location + arguments, standardInput: input, environment: environment)
    }

    /// Runs `git <arguments>` and returns standard output; a non-zero exit throws `GitError`.
    func checked(_ arguments: [String], in directory: String?, input: Data? = nil) throws -> Data {
        try Self.standardOutput(of: try run(arguments, in: directory, input: input), arguments, in: directory)
    }

    /// `output`'s standard output, or a `GitError` naming `git <arguments>` for a non-zero exit.
    static func standardOutput(of output: CommandOutput, _ arguments: [String], in directory: String?) throws -> Data {
        guard output.exitStatus == 0 else {
            let location = directory.map { ["-C", $0] } ?? []
            throw GitError(command: location + arguments, exitStatus: output.exitStatus, stderr: output.stderr)
        }
        return output.stdout
    }

    /// Standard output's lines, empty lines left out.
    func lines(_ arguments: [String], in directory: String?, input: Data? = nil) throws -> [String] {
        let text = String(bytes: try checked(arguments, in: directory, input: input), encoding: .utf8) ?? ""
        return text.split(whereSeparator: \.isNewline).map(String.init)
    }

    /// Whether `git <arguments>` exits zero.
    func succeeds(_ arguments: [String], in directory: String?) -> Bool {
        (try? run(arguments, in: directory).exitStatus) == 0
    }
}
