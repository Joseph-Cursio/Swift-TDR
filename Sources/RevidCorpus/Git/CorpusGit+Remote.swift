import Foundation

/// The commands that talk to a clone's remote: full clones (never partial or blobless, so the
/// screen reads every object offline), fetches, pull-request heads and submodules. Each is tried again
/// when the network or the server failed (``RemoteFailure/transient``), and says afterwards whether the
/// remote lacks the object or gave no answer (``FetchOutcome``).
extension CorpusGit {
    /// Tries per remote command, the first included.
    static let maximumAttempts = 4

    /// Runs `git <arguments>` in `directory`, again after 2, 4 and 8 seconds while it fails transiently,
    /// and returns the last try's output. A failed `git clone` removes what it created, so the same clone
    /// can run again.
    private func runRemote(_ arguments: [String], in directory: String?) throws -> CommandOutput {
        var attempt = 1
        while true {
            let output = try run(arguments, in: directory)
            guard output.exitStatus != 0, attempt < Self.maximumAttempts,
                  RemoteFailure(stderr: output.stderr) == .transient else {
                return output
            }
            pause(GitHubCLIHost.delay(afterAttempt: attempt))
            attempt += 1
        }
    }

    /// Runs a remote command; nil when it succeeded, else what its failure says and git's message.
    private func remoteFailure(
        _ arguments: [String], in directory: String?
    ) -> (failure: RemoteFailure, message: String)? {
        do {
            let output = try runRemote(arguments, in: directory)
            return output.exitStatus == 0
                ? nil : (RemoteFailure(stderr: output.stderr), Self.message(of: output))
        } catch {
            return (.other, String(describing: error))
        }
    }

    /// The first `fatal:` or `error:` line of a failed command's standard error, else its first line.
    static func message(of output: CommandOutput) -> String {
        let lines = output.stderr.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.first { $0.hasPrefix("fatal:") || $0.hasPrefix("error:") } ?? lines.first
            ?? "git exited \(output.exitStatus) with no message"
    }

    private static func cloneArguments(_ url: String, to path: String, checkout: Bool) -> [String] {
        ["clone", "--quiet"] + (checkout ? [] : ["--no-checkout"]) + ["--", url, path]
    }

    /// A full clone of `url` into `path`, with a checkout (submodules are initialised from it). git runs
    /// with no `-C`, so `path` is absolute.
    func clone(_ url: String, to path: String) throws {
        let arguments = Self.cloneArguments(url, to: path, checkout: true)
        _ = try Self.standardOutput(of: try runRemote(arguments, in: nil), arguments, in: nil)
    }

    /// A full clone of the submodule repository `url` into `path`, without a checkout, since it is written
    /// beside an unrelated one. git runs in `directory`, which a relative `url` or `path` would resolve
    /// against. `absent` when no remote serves the repository.
    func cloneSubmodule(_ url: String, to path: String, in directory: String) -> FetchOutcome {
        guard let (failure, message) = remoteFailure(
            Self.cloneArguments(url, to: path, checkout: false), in: directory
        ) else {
            return .present
        }
        return [.objectAbsent, .repositoryAbsent].contains(failure) ? .absent : .unreached(message)
    }

    /// ``fetchOrigin(in:)``'s command.
    private static let fetchOriginArguments = ["fetch", "--quiet", "--force", "--tags", "origin"]

    /// Fetches every branch and tag of `origin`.
    func fetchOrigin(in root: String) throws {
        _ = try Self.standardOutput(
            of: try runRemote(Self.fetchOriginArguments, in: root), Self.fetchOriginArguments, in: root
        )
    }

    /// Fetches `refs/pull/<number>/head` into `refs/corpus/pull/<number>`.
    func fetchPullHead(_ number: Int, in root: String) -> FetchOutcome {
        let refspec = "+\(Self.remotePullRef(number)):\(Self.pullRef(number))"
        guard let (failure, message) = remoteFailure(["fetch", "--quiet", "origin", refspec], in: root) else {
            return .present
        }
        return failure == .objectAbsent ? .absent : .unreached(message)
    }

    /// The local ref a pull request's head is fetched into.
    static func pullRef(_ number: Int) -> String {
        "refs/corpus/pull/\(number)"
    }

    /// GitHub's ref for a pull request's head.
    static func remotePullRef(_ number: Int) -> String {
        "refs/pull/\(number)/head"
    }

    /// Makes `commit` present: fetched by name from `origin`, else with every branch and tag. `absent`
    /// only on an answer: the remote said it has no such commit, or it does not serve commits by name and
    /// every branch and tag was fetched without it. A connection that failed says nothing.
    func fetchCommit(_ commit: String, in root: String) -> FetchOutcome {
        if commitExists(commit, in: root) {
            return .present
        }
        guard !commit.hasPrefix("-") else {
            return .absent
        }
        let named = remoteFailure(["fetch", "--quiet", "origin", commit], in: root)
        if commitExists(commit, in: root) {
            return .present
        }
        if let named, named.failure == .transient {
            return .unreached(named.message)
        }
        let everything = remoteFailure(Self.fetchOriginArguments, in: root)
        if commitExists(commit, in: root) {
            return .present
        }
        guard let named, named.failure != .objectAbsent else {
            return .absent
        }
        guard named.failure == .refusedByName else {
            return .unreached(named.message)
        }
        return everything.map { .unreached($0.message) } ?? .absent
    }

    /// `remote.origin.url`, or nil.
    func originURL(in root: String) -> String? {
        try? lines(["config", "--get", "remote.origin.url"], in: root).first
    }

    /// `git submodule update --init -- <path>`: initialises the submodule the checkout records at
    /// `path`. `absent` when the checkout does not record it, or its repository is gone or refused.
    func initSubmodule(_ path: String, in root: String) -> FetchOutcome {
        guard let (failure, message) = remoteFailure(
            ["submodule", "update", "--init", "--quiet", "--", path], in: root
        ) else {
            return .present
        }
        return [.objectAbsent, .repositoryAbsent, .notRecorded].contains(failure) ? .absent : .unreached(message)
    }

    /// The URL `.gitmodules` at `commit` gives the submodule at `path`, as written there.
    func submoduleURL(_ path: String, at commit: String, in root: String) -> String? {
        let blob = ["config", "--blob", "\(commit):.gitmodules"]
        guard let entries = try? lines(blob + ["--get-regexp", #"^submodule\..*\.path$"#], in: root) else {
            return nil
        }
        for entry in entries {
            guard let space = entry.firstIndex(of: " "), entry[entry.index(after: space)...] == path else {
                continue
            }
            let key = entry[..<space]
            guard key.hasPrefix("submodule."), key.hasSuffix(".path") else {
                continue
            }
            let name = key.dropFirst("submodule.".count).dropLast(".path".count)
            return try? lines(blob + ["--get", "submodule.\(name).url"], in: root).first
        }
        return nil
    }
}
