import Foundation
import TDReviewCore

/// Runs the TD-Review binary as a child process, one at a time (two arms never overlap on one machine,
/// PRD §16's owner decision), through a ``CommandRunner`` the tests replace. Its children inherit
/// the environment without the variables that would point git at another repository.
public struct TDReviewRunner {
    /// The TD-Review binary's absolute path.
    public let binary: String
    let runner: any CommandRunner
    let clock: RunClock

    /// A runner of the binary at `binary` (made absolute against the current directory), on
    /// `runner` (a ``ProcessCommandRunner`` when nil) and timed by `clock`.
    public init(binary: String, runner: (any CommandRunner)? = nil, clock: RunClock = .monotonic) {
        self.binary = URL(fileURLWithPath: binary).standardizedFileURL.path
        self.runner = runner ?? ProcessCommandRunner(removedVariables: CorpusGit.redirectingVariables)
        self.clock = clock
    }

    /// `td-review pr`'s arguments for one pull request: the landed pair at Tier 0 (R00 and R11, the
    /// base and head builds), JSON, EX-10's cutoff at the merge day, and the corpus's own
    /// configuration so no repository's `.td-review.yml` applies.
    public static func prArguments(
        packagePath: String,
        base: String,
        head: String,
        cutoff: String,
        config: String
    ) -> [String] {
        [
            "pr", "--package-path", packagePath, "--base", base, "--head", head, "--tier", "0",
            "--format", "json", "--resolution-cutoff", cutoff, "--config", config,
            // `BuildEntryReader` takes the first line that is no warning for the error.
            "--quiet",
        ]
    }

    /// The first line of `td-review --version`.
    public func version() throws -> String {
        let output = try runner.run([binary, "--version"], standardInput: nil, environment: [:])
        let text = String(bytes: output.stdout, encoding: .utf8) ?? ""
        guard output.exitStatus == 0,
              let line = text.split(whereSeparator: \.isNewline).first.map(String.init), !line.isEmpty else {
            throw CorpusError.missingInput("\(binary) --version printed no version (exit \(output.exitStatus))")
        }
        return line.trimmingCharacters(in: .whitespaces)
    }

    /// `td-review rules`'s output: the binary's rule document (FI-5), which the build compares with the
    /// checkout's so a binary built from another rule table is refused.
    public func rules() throws -> String {
        let output = try runner.run([binary, "rules"], standardInput: nil, environment: ["LC_ALL": "C"])
        guard output.exitStatus == 0, let text = String(bytes: output.stdout, encoding: .utf8) else {
            throw CorpusError.missingInput("\(binary) rules printed no rule document (exit \(output.exitStatus))")
        }
        return text
    }

    /// The rule document this checkout's rule table gives, as `td-review rules` prints it; computed once
    /// per process, since FI-5's enumeration takes seconds.
    public static func expectedRules() throws -> String {
        try checkoutRules.get()
    }

    private static let checkoutRules: Result<String, CorpusError> = {
        let table: RuleTable
        do {
            table = try RuleTable.standard()
        } catch {
            return .failure(CorpusError.invalidInput("the rule table does not load: \(String(describing: error))"))
        }
        return .success(RuleDocument.markdown(table: table, enumeration: RuleEnumeration.run(table: table)))
    }()

    /// The SHA-256 of the binary's bytes (symbolic links followed): what tells two TD-Review builds apart,
    /// since `td-review --version` is the same on every commit.
    public func binaryDigest() throws -> String {
        let url = URL(fileURLWithPath: binary).resolvingSymlinksInPath()
        guard let data = try? Data(contentsOf: url) else {
            throw CorpusError.missingInput("the TD-Review binary \(binary) does not read")
        }
        return ContentHash.sha256(data)
    }

    /// Runs `td-review pr` on one pull request and captures its exit code, output and wall time.
    public func pr(packagePath: String, base: String, head: String, cutoff: String, config: String) throws
        -> TDReviewRunResult {
        let arguments = Self.prArguments(
            packagePath: packagePath, base: base, head: head, cutoff: cutoff, config: config
        )
        let mark = clock.mark()
        let output = try runner.run([binary] + arguments, standardInput: nil, environment: [:])
        let seconds = (clock.elapsed(since: mark.now) * 1_000).rounded() / 1_000
        return TDReviewRunResult(
            exitCode: output.exitStatus,
            stdout: output.stdout,
            stderr: output.stderr,
            wallSeconds: seconds,
            suspendedSeconds: clock.suspendedSeconds(since: mark).map { ($0 * 1_000).rounded() / 1_000 },
            signal: output.signal
        )
    }
}
