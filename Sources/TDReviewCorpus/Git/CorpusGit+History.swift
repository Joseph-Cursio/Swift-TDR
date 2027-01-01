import Foundation

/// History queries in a clone: commits, parents, merge bases, revision lists and patch IDs.
extension CorpusGit {
    /// The full SHA of the commit `revision` names, or nil when the clone has no such commit.
    func resolve(_ revision: String, in root: String) -> String? {
        guard !revision.hasPrefix("-"),
              let output = try? run(
                  ["rev-parse", "--verify", "--quiet", "--end-of-options", "\(revision)^{commit}"], in: root
              ),
              output.exitStatus == 0 else {
            return nil
        }
        let sha = (String(bytes: output.stdout, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return sha.isEmpty ? nil : sha
    }

    /// Whether the clone has the commit `revision`.
    func commitExists(_ revision: String, in root: String) -> Bool {
        resolve(revision, in: root) != nil
    }

    /// The parents of `commit`, in order.
    func parents(of commit: String, in root: String) throws -> [String] {
        let line = try lines(["rev-list", "--parents", "-n", "1", "--end-of-options", commit], in: root).first ?? ""
        return Array(line.split(separator: " ").map(String.init).dropFirst())
    }

    /// The best common ancestor of `first` and `second`, or nil when they have none.
    func mergeBase(_ first: String, _ second: String, in root: String) -> String? {
        guard let output = try? run(["merge-base", "--end-of-options", first, second], in: root),
              output.exitStatus == 0 else {
            return nil
        }
        let sha = (String(bytes: output.stdout, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return sha.isEmpty ? nil : sha
    }

    /// Whether `ancestor` is `descendant` or one of its ancestors (`git merge-base --is-ancestor`); false
    /// when either is missing.
    func isAncestor(_ ancestor: String, of descendant: String, in root: String) -> Bool {
        guard let output = try? run(
            ["merge-base", "--is-ancestor", "--end-of-options", ancestor, descendant], in: root
        ) else {
            return false
        }
        return output.exitStatus == 0
    }

    /// `git rev-list <arguments>`'s commits.
    func revList(_ arguments: [String], in root: String) throws -> [String] {
        try lines(["rev-list"] + arguments, in: root)
    }

    /// `git patch-id --stable` of each commit, by commit. A commit with no diff against its first
    /// parent (empty, or a merge, whose diff is not shown) has no patch ID and is left out.
    func patchIDs(of commits: [String], in root: String) throws -> [String: String] {
        guard !commits.isEmpty else {
            return [:]
        }
        let show = [
            "show", "--no-color", "--no-ext-diff", "--no-textconv", "--diff-merges=off", "--format=commit %H",
            "--patch", "--end-of-options",
        ]
        let patches = try checked(show + commits, in: root)
        let output = try lines(["patch-id", "--stable"], in: root, input: patches)
        var ids: [String: String] = [:]
        for line in output {
            let fields = line.split(separator: " ")
            if fields.count == 2 {
                ids[String(fields[1])] = String(fields[0])
            }
        }
        return ids
    }

    /// The ``CommitIdentity`` of each commit, by commit.
    func commitIdentities(of commits: [String], in root: String) throws -> [String: CommitIdentity] {
        guard !commits.isEmpty else {
            return [:]
        }
        let show = ["show", "-s", "-z", "--no-show-signature", "--format=%H%x1f%ae%x1f%at%x1f%s", "--end-of-options"]
        var identities: [String: CommitIdentity] = [:]
        for record in try checked(show + commits, in: root).split(separator: 0) {
            let line = (String(bytes: record, encoding: .utf8) ?? "").trimmingCharacters(in: .newlines)
            let fields = line.split(separator: "\u{1F}", omittingEmptySubsequences: false).map(String.init)
            if fields.count == 4 {
                identities[fields[0]] = CommitIdentity(
                    authorEmail: fields[1], authorTime: fields[2], subject: fields[3]
                )
            }
        }
        return identities
    }

    /// The submodule commits (gitlinks) of `commit`, by repository-relative path.
    func gitlinks(at commit: String, in root: String) throws -> [String: String] {
        let listing = try checked(["ls-tree", "-r", "-z", "--full-tree", "--end-of-options", commit], in: root)
        var links: [String: String] = [:]
        for record in listing.split(separator: 0) {
            guard let line = String(bytes: record, encoding: .utf8), let tab = line.firstIndex(of: "\t") else {
                continue
            }
            let fields = line[..<tab].split(separator: " ")
            if fields.count == 3, fields[1] == "commit" {
                links[String(line[line.index(after: tab)...])] = String(fields[2])
            }
        }
        return links
    }
}
