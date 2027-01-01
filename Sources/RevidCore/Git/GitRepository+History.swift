import Foundation

/// How commits and branches relate, for ``BaseCheck`` (E134). Read-only, as everything in ``GitRepository``.
extension GitRepository {
    /// The best common ancestor of two revisions; `nil` when they have none, or when a shallow copy lacks it.
    func commonCommit(_ first: String, _ second: String) throws -> String? {
        let command = ["-C", root, "merge-base", try resolveCommit(first), try resolveCommit(second)]
        let output = try GitProcess.run(command)
        // Git exits with 1, and prints nothing, when there is none.
        if output.exitStatus == 1, output.stdout.isEmpty {
            return nil
        }
        guard output.exitStatus == 0 else {
            throw GitError(command: command, exitStatus: output.exitStatus, stderr: output.stderr)
        }
        return try GitProcess.text(output.stdout, command: command).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// How many commits `revision` has that `other` hasn't.
    func commitCount(in revision: String, notIn other: String) throws -> Int {
        let range = "\(try resolveCommit(other))..\(try resolveCommit(revision))"
        return Int(try GitProcess.line(["-C", root, "rev-list", "--count", range])) ?? 0
    }

    /// Whether a comparison of `base` with `head` shows something that changed from `start` to `base` another way than
    /// `base` has it.
    func undoes(since start: String, base: String, head: String) throws -> Bool {
        let changed = Set(try changedPaths(start, base))
        return try changedPaths(base, head).contains(where: changed.contains)
    }

    /// The files and submodules outside `prefix` whose contents differ between two commits, relative to ``root`` and
    /// sorted (E137). As in ``ChangedPathDiff``, a renamed file has both its names here, and one whose mode alone
    /// changed isn't listed, unless a file became a symbolic link or the reverse.
    /// Nothing for the repository root, which has no outside.
    public func changedPaths(_ first: String, _ second: String, outside prefix: String) throws -> [String] {
        let directory = ChangedPathDiff.normalisedPrefix(prefix)
        guard !directory.isEmpty else {
            return []
        }
        // Without the last option git leaves out a submodule that `.gitmodules` says to ignore, though it is built.
        let command = [
            "-C", root, "diff-tree", "-r", "-z", "--raw", "--no-abbrev", "--no-renames", "--ignore-submodules=none",
            first, second,
        ]
        var records = GitProcess.pathRecords(try GitProcess.checked(command))[...]
        var paths: [String] = []
        // `-z` writes `:<mode> <mode> <object> <object> <status>\0<path>\0`.
        while let record = records.popFirst(), let path = records.popFirst() {
            let fields = record.split(separator: " ")
            guard fields.count == 5, path != directory,
                  ChangedPathDiff.packageRelativePath(path, prefix: directory) == nil else {
                continue
            }
            // The first three digits of a mode say what the entry is: 100 a file, 120 a link, 160 a submodule.
            if fields[2] != fields[3] || fields[0].dropFirst().prefix(3) != fields[1].prefix(3) {
                paths.append(path)
            }
        }
        return paths.sorted()
    }

    /// As raw bytes, since a path needn't be UTF-8.
    private func changedPaths(_ first: String, _ second: String) throws -> [Data] {
        try GitProcess.checked(["-C", root, "diff-tree", "-r", "-z", "--name-only", "--no-renames", first, second])
            .split(separator: 0)
    }

    /// The remote, if there is just one and a shell reads its name as it is.
    func onlyRemote() -> String? {
        guard let text = try? GitProcess.line(["-C", root, "remote"]), !text.isEmpty,
              text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "-_.".contains($0)) }) else {
            return nil
        }
        return text
    }

    /// Whether the copy was made with only part of the history (`git clone --depth`).
    func isShallow() throws -> Bool {
        try GitProcess.line(["-C", root, "rev-parse", "--is-shallow-repository"]) == "true"
    }

    /// Whether the remote branch `name`, such as `upstream/main`, was fetched.
    func hasRemoteBranch(_ name: String) throws -> Bool {
        try commitExists("refs/remotes/\(name)")
    }

    /// The remote branch that the checked-out branch follows, such as `upstream/main`. `nil` when it follows none, or
    /// one of its own name, which is where it is pushed.
    func followedRemoteBranch() throws -> String? {
        let current = try GitProcess.run(["-C", root, "symbolic-ref", "--quiet", "--short", "HEAD"])
        let command = ["-C", root, "rev-parse", "--symbolic-full-name", "@{upstream}"]
        let followed = try GitProcess.run(command)
        guard current.exitStatus == 0, followed.exitStatus == 0 else {
            return nil
        }
        // A name that isn't UTF-8 is none to warn with.
        guard let own = String(bytes: current.stdout, encoding: .utf8).map(GitProcess.dropOneTrailingNewline),
              let name = String(bytes: followed.stdout, encoding: .utf8).map(GitProcess.dropOneTrailingNewline),
              name.hasPrefix("refs/remotes/"), !name.hasSuffix("/\(own)"), try commitExists(name) else {
            return nil
        }
        return String(name.dropFirst("refs/remotes/".count))
    }
}
