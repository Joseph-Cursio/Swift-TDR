import Foundation

/// IN-1, E134: there is no base to compare the head with. A usage error: the CLI prints it and exits 2.
public struct MissingBaseError: Error, Hashable, Sendable, CustomStringConvertible {
    /// What is missing, then what to do about it on a second line.
    public var description: String

    init(_ problem: String, advice: String) {
        description = "\(problem)\n\(advice)"
    }
}

/// E134: whether the base is the commit the head's branch started from. Where it isn't, what other people changed can
/// read as the branch's own, so a warning says how many commits that is and which base leaves them out.
struct BaseCheck {
    /// A branch that has the project's commits, and where the head left it.
    private struct Start {
        var branch: String
        var commit: String
    }

    let repository: GitRepository
    /// The head as the user named it, `HEAD` by default.
    let headName: String
    let head: String

    private static let baseAdvice = "Pass `--base <branch>` to name the branch to compare with"

    // MARK: - A base that was given

    /// Empty when `base`, which the user called `name`, leads to no more than the head's own changes.
    func warnings(givenBase base: String, name: String) throws -> [String] {
        let (baseName, shownHead) = (Self.shown(name), Self.shown(headName))
        guard let start = try repository.commonCommit(head, base) else {
            return [
                "`\(baseName)` and `\(shownHead)` have no commit in common here, so changes that others made on "
                    + "`\(baseName)` can't be told from this branch's, and can be shown as if it had undone them"
                    + (try repository.isShallow() ? ". " + fetchAdvice() : ""),
            ]
        }
        // Only to word the advice, so a default branch that can't be read doesn't stop the run.
        let branch = (try? repository.defaultBranchIfAny()).flatMap(\.self)
        let newest = try branch.flatMap(newestStart)
        guard start != base else {
            // An old commit may be meant. A main that is out of date hardly is.
            guard let branch, let newest, Self.isMain(name, of: branch) else {
                return []
            }
            return try staleWarning(base: base, branch: baseName, newest: newest)
        }
        guard start != head else {
            let more = Self.commits(try repository.commitCount(in: base, notIn: head))
            return [
                "`\(baseName)` has everything that `\(shownHead)` has, and \(more) more, shown here as if undone. "
                    + "To compare the other way round, swap `--base` and `--head`",
            ]
        }
        // A branch that was squashed into main has other commits than main, and the same text.
        guard try repository.undoes(since: start, base: base, head: head) else {
            return []
        }
        let missing = Self.commits(try repository.commitCount(in: base, notIn: head))
        return [
            "`\(baseName)` has \(missing) that `\(shownHead)` doesn't have, and what changed there is shown here as if "
                + "this branch had undone it. " + (try advice(commonWithBase: start, branch: branch, newest: newest)),
        ]
    }

    /// Which base to take instead. The last commit in common with the given base can be older than the branch: a
    /// release branch left main before it did.
    private func advice(commonWithBase start: String, branch: String?, newest: Start?) throws -> String {
        guard let branch, let newest, try repository.commonCommit(start, newest.commit) == start else {
            return "Pass `--base \(start.prefix(12))` to compare with the last commit that both have"
        }
        let isDefault = try repository.commonCommit(head, branch) == newest.commit
        return (isDefault ? "Leave out `--base`" : "Pass `--base \(newest.commit.prefix(12))`")
            + " to compare with the commit where this branch left `\(Self.shown(newest.branch))`"
    }

    // MARK: - The default base

    /// Where the head left `branch`, the default branch.
    func start(from branch: String) throws -> String {
        if let start = try repository.commonCommit(head, branch) {
            return start
        }
        throw MissingBaseError(
            "`\(Self.shown(headName))` and `\(Self.shown(branch))` have no commit in common here, "
                + "so there is no base to compare with",
            advice: try repository.isShallow() ? fetchAdvice() : Self.baseAdvice
        )
    }

    /// What to say when no default branch was found.
    func noDefaultBranch() throws -> MissingBaseError {
        MissingBaseError(
            "no default branch to compare with: refs/remotes/origin/HEAD is not set and neither main nor master exists",
            advice: try repository.isShallow()
                ? "\(fetchAdvice()). If the main branch isn't `origin/main` or `origin/master`, "
                    + "then name it with `--base`"
                : Self.baseAdvice
        )
    }

    /// A fork's main, or a local one, can be older than the main the branch was made from. Then the branch has
    /// commits of the project's that `branch`, the default branch, lacks.
    func warnings(defaultBase base: String, branch: String) throws -> [String] {
        guard let newest = try newestStart(branch) else {
            return []
        }
        return try staleWarning(base: base, branch: Self.shown(branch), newest: newest)
    }

    private func staleWarning(base: String, branch: String, newest: Start) throws -> [String] {
        guard newest.commit != base, try repository.commonCommit(newest.commit, base) == base else {
            return []
        }
        let other = Self.shown(newest.branch)
        return [
            "\(Self.commits(try repository.commitCount(in: newest.commit, notIn: base))) of `\(other)` that "
                + "`\(branch)` doesn't have can be shown here as this branch's work. Pass "
                + "`--base \(newest.commit.prefix(12))` to compare with the commit where this branch left `\(other)`",
        ]
    }

    // MARK: - The project's main

    /// The newest commit at which the head left `branch`, the default branch, or another that may be the project's
    /// main: `upstream`'s and `origin`'s of the same name, and the one that the checked-out branch was made from. Not
    /// the branch it is pushed to, and no local one: those can have the author's own commits. Nor does a branch count
    /// that has all of the head.
    private func newestStart(_ branch: String) throws -> Start? {
        let name = Self.name(of: branch)
        var others = ["upstream/\(name)", "origin/\(name)", "upstream/main", "upstream/master", "upstream/HEAD"]
        if headName == "HEAD", let followed = try repository.followedRemoteBranch(), followed.hasSuffix("/\(name)") {
            others.append(followed)
        }
        var newest = try repository.commonCommit(head, branch).map { Start(branch: branch, commit: $0) }
        for other in others where try repository.hasRemoteBranch(other) {
            guard let commit = try repository.commonCommit(head, "refs/remotes/\(other)"), commit != head else {
                continue
            }
            let isNewer = try newest.map { found in
                try found.commit != commit && repository.commonCommit(found.commit, commit) == found.commit
            }
            if isNewer ?? true {
                newest = Start(branch: other, commit: commit)
            }
        }
        return newest
    }

    /// `main` for `origin/main`.
    private static func name(of branch: String) -> String {
        for remote in ["origin/", "upstream/"] where branch.hasPrefix(remote) {
            return String(branch.dropFirst(remote.count))
        }
        return branch
    }

    private static func isMain(_ name: String, of branch: String) -> Bool {
        Self.name(of: name) == Self.name(of: branch)
    }

    // MARK: - Words

    /// For a copy made with `git clone --depth`. A plain `--unshallow` completes only the branches the copy has.
    private func fetchAdvice() -> String {
        let remote = repository.onlyRemote() ?? "origin"
        return "This copy has only part of the history. Fetch the rest with "
            + "`git fetch --unshallow \(remote) '+refs/heads/*:refs/remotes/\(remote)/*'` "
            + "(in GitHub's checkout action: `fetch-depth: 0`)"
    }

    private static func commits(_ count: Int) -> String {
        "\(count) \(count == 1 ? "commit" : "commits")"
    }

    /// A name from the repository between the backticks of a warning, which the comment shows as code (NFR-14). Git
    /// allows a backtick in a name, and characters that change what a terminal shows: each becomes a question mark.
    private static func shown(_ name: String) -> String {
        String(name.map { character in
            character == "`" || ClassificationTextQuoting.quoted(String(character)) != String(character)
                ? "?" : character
        })
    }
}
