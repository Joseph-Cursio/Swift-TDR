import Foundation
import TDReviewCore

/// `corpus fetch`.
public extension CorpusOperations {
    /// The clone URL of a drawn repository on GitHub.
    static func gitHubRemote(_ repository: DrawRepo) -> String {
        "https://github.com/\(repository.nameWithOwner).git"
    }

    /// Brings a full clone of every repository of the draw `name` with drawn pull requests up to
    /// date under `clones/<database_id>` (cloned from `remote`, or fetched when present), fetches each
    /// drawn pull request's `refs/pull/<N>/head` into `refs/corpus/pull/<N>`, fetches by name any of
    /// its merge commit, parents and head commit still missing, and makes the gitlinks of the commits
    /// its landed pair can use present (``SubmoduleFetcher``, E13). A failed connection is tried again;
    /// what still fails is recorded in the report, apart from what the remote does not have, and the
    /// other repositories are fetched all the same (``FetchReport/exitStatus``). Refuses a draw the ledger
    /// does not record, and a clones directory inside the corpus's own repository or inside any git work
    /// tree: clones are never committed.
    @discardableResult
    static func fetchDraw(
        _ name: String,
        clones: URL,
        store: CorpusStore,
        git: CorpusGit = CorpusGit(),
        remote: (DrawRepo) -> String = gitHubRemote
    ) throws -> FetchReport {
        try store.requireLedgerEntry(name)
        let draw = try store.readDraw(name)
        try refuseInsideWorkTree(clones, store: store, git: git)
        try FileManager.default.createDirectory(at: clones, withIntermediateDirectories: true)
        var repositories: [FetchedRepository] = []
        for repository in draw.repos {
            let pullRequests = draw.prs.filter { $0.databaseId == repository.databaseId }
            guard !pullRequests.isEmpty else {
                continue
            }
            let root = clones.appendingPathComponent(String(repository.databaseId), isDirectory: true).path
            repositories.append(
                fetchRepository(repository, pullRequests: pullRequests, root: root, git: git, url: remote(repository))
            )
        }
        return FetchReport(name: name, repositories: repositories)
    }

    /// One repository's clone and its pull requests' objects.
    private static func fetchRepository(
        _ repository: DrawRepo,
        pullRequests: [DrawnPullRequest],
        root: String,
        git: CorpusGit,
        url: String
    ) -> FetchedRepository {
        var fetched = FetchedRepository(
            databaseId: repository.databaseId,
            nameWithOwner: repository.nameWithOwner,
            action: .cloned,
            detail: nil,
            pullRequests: []
        )
        do {
            if FileManager.default.fileExists(atPath: root + "/.git") {
                fetched.action = .fetched
                fetched.detail = try updateClone(root, git: git)
            } else {
                try git.clone(url, to: root)
            }
        } catch {
            fetched.action = .failed
            fetched.detail = String(describing: error).replacingOccurrences(of: root, with: "<clone>")
            fetched.pullRequests = pullRequests.map { pullRequest in
                FetchedPullRequest(id: pullRequest.id)
            }
            return fetched
        }
        fetched.pullRequests = pullRequests.sorted { $0.number < $1.number }.map { pullRequest in
            fetchPullRequest(pullRequest, root: root, git: git)
        }
        return fetched
    }

    /// Fetches an existing clone's branches and tags. A failure that is not about the remote (two branch
    /// names that cannot both be refs, such as a deleted `foo` the clone still has and a new `foo/bar`) is
    /// returned, not thrown: each pull request's ref and commits are fetched by name all the same.
    private static func updateClone(_ root: String, git: CorpusGit) throws -> String? {
        do {
            try git.fetchOrigin(in: root)
            return nil
        } catch let error as GitError where RemoteFailure(stderr: error.stderr) == .other {
            return "not every branch was updated: "
                + error.description.replacingOccurrences(of: root, with: "<clone>")
        }
    }

    /// One pull request's head ref, commits and submodule commits. Once the remote has answered for the ref
    /// and every commit, the clone records the answers (``FetchRecord``), so the screen can tell a commit that is gone
    /// from one that was not fetched.
    private static func fetchPullRequest(
        _ pullRequest: DrawnPullRequest, root: String, git: CorpusGit
    ) -> FetchedPullRequest {
        var fetched = FetchedPullRequest(id: pullRequest.id)
        var messages: [String] = []
        switch git.fetchPullHead(pullRequest.number, in: root) {
        case .present:
            fetched.pullRef = true

        case .absent:
            break

        case .unreached(let message):
            fetched.unfetched.append(CorpusGit.remotePullRef(pullRequest.number))
            messages.append(message)
        }
        let needed = Set([pullRequest.mergeCommit, pullRequest.headRefOid] + pullRequest.mergeParents)
        for commit in needed.sorted() {
            switch git.fetchCommit(commit, in: root) {
            case .present:
                break

            case .absent:
                fetched.missingCommits.append(commit)

            case .unreached(let message):
                fetched.unfetched.append(commit)
                messages.append(message)
            }
        }
        if fetched.unfetched.isEmpty {
            do {
                let pullRef = fetched.pullRef ? [] : [CorpusGit.remotePullRef(pullRequest.number)]
                try FetchRecord(root: root).write(
                    absent: fetched.missingCommits + pullRef, pullRequest: pullRequest.number
                )
            } catch {
                fetched.unfetched.append("the clone's fetch record")
                messages.append(error.localizedDescription)
            }
        }
        let landed = landedCommits(pullRequest, git: git, root: root)
        let submodules = SubmoduleFetcher(git: git).fetch(commits: landed, in: root)
        fetched.missingSubmodules = submodules.missing
        fetched.unfetched += submodules.unfetched
        messages += [submodules.detail].compactMap(\.self)
        fetched.detail = messages.first?.replacingOccurrences(of: root, with: "<clone>")
        return fetched
    }

    /// The commits whose gitlinks a pull request's fetch initialises, present in the clone, each once:
    /// the merge commit, its first parent, the landed base the screen will read
    /// (``MergeMethodInference``: `merge~c` for a rebase of c own commits, a fast-forward's base, else the
    /// first parent), and `merge~(GitHub's commit count)`, which covers the rebase base when the pull ref
    /// is missing and the branch held no merge commit.
    static func landedCommits(_ pullRequest: DrawnPullRequest, git: CorpusGit, root: String) -> [String] {
        var landed = [pullRequest.mergeCommit] + pullRequest.mergeParents.prefix(1)
        if let pairs = try? MergeMethodInference(git: git, root: root).infer(pullRequest) {
            landed.append(pairs.landedBase)
        }
        if pullRequest.commitCount > 1,
           let counted = git.resolve("\(pullRequest.mergeCommit)~\(pullRequest.commitCount)", in: root) {
            landed.append(counted)
        }
        var seen: Set<String> = []
        return landed.filter { seen.insert($0).inserted && git.commitExists($0, in: root) }
    }

    /// Throws ``CorpusError/refusal(_:)`` when `clones` is inside the git work tree that holds the
    /// corpus directory, or inside any git work tree at all (its nearest existing ancestor answers
    /// `git rev-parse --show-toplevel`, run through `git`'s pinned environment, so no inherited
    /// `GIT_DIR` decides it). Nothing is created before the check.
    private static func refuseInsideWorkTree(_ clones: URL, store: CorpusStore, git: CorpusGit) throws {
        let path = resolvedPath(clones)
        if let repository = try? GitRepository.discover(containing: store.root.path) {
            let top = resolvedPath(URL(fileURLWithPath: repository.root))
            if path == top || path.hasPrefix(top + "/") {
                throw CorpusError.refusal(
                    "the clones directory \(clones.path) is inside the repository at \(top); clones are never committed"
                )
            }
        }
        let ancestor = existingAncestor(clones).path
        guard let output = try? git.run(["rev-parse", "--show-toplevel"], in: ancestor), output.exitStatus == 0 else {
            return
        }
        let top = (String(bytes: output.stdout, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        throw CorpusError.refusal(
            "the clones directory \(clones.path) is inside the git work tree at \(top); clones are never committed"
        )
    }

    /// The nearest ancestor of `url` (itself included) that exists.
    private static func existingAncestor(_ url: URL) -> URL {
        var existing = url.standardizedFileURL
        while !FileManager.default.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
            existing.deleteLastPathComponent()
        }
        return existing
    }

    /// `url`'s path with symbolic links resolved in its nearest existing ancestor, so a directory
    /// not created yet compares like one that exists.
    private static func resolvedPath(_ url: URL) -> String {
        var existing = url.standardizedFileURL
        var rest: [String] = []
        while !FileManager.default.fileExists(atPath: existing.path), existing.pathComponents.count > 1 {
            rest.insert(existing.lastPathComponent, at: 0)
            existing.deleteLastPathComponent()
        }
        var resolved = existing.resolvingSymlinksInPath()
        for component in rest {
            resolved.appendPathComponent(component)
        }
        return resolved.path
    }
}
