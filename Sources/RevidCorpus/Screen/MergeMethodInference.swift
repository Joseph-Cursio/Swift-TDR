/// How a drawn pull request landed, from its merge commit in the clone (the landed pair is the
/// primary pair; the reviewed pair is recorded beside it when the pull ref was fetched):
///
/// - Two parents: `merge`, landed base the first parent.
/// - One parent and more than one commit, with `refs/corpus/pull/<N>` fetched: the pull request's own
///   commits are its non-merge commits since its merge base with the first parent (c of them; GitHub's
///   commit count also counts merge commits, which a rebase does not replay). When the c first-parent
///   commits ending at the merge commit (`merge~(c-1)` … `merge`) match them in order by author email,
///   author time and subject (what a rebase keeps and a squash does not), `rebase` with landed base
///   `merge~c`; `git patch-id --stable` is compared only for the detail, since a rebase onto a moved
///   base changes the patch ID of a commit whose context lines moved. When they do not match: `squash`
///   if the merge commit matches none of the pull request's commits, else `unknown` with a detail,
///   landed base the first parent. One own commit is a `squash` (a one-commit rebase lands the same
///   pair).
///   Without the pull ref the commits cannot be compared: `unknown`, landed base the first parent.
/// - One parent and one commit: `squash`.
///
/// Before any of these, a fast-forward: the merge commit is the pull request's `headRefOid`, or an
/// ancestor of the fetched pull ref (the branch was pushed to the default branch as it was, so GitHub
/// records its head as the merge commit and no commit was created). Its parents are the branch's own,
/// so neither the first parent nor a squash reading applies. The landed base is the default branch's
/// commit before the push: the latest of these proper ancestors of the merge commit, when one descends
/// from every other: the branch's first-parent fork point `tip~c` (`tip` the pull ref, else the merge
/// commit; `c` GitHub's commit count, which counts the branch's merge commits as its first-parent
/// chain does), the merge commit's second parent (a "merge main into feature" head, whose main side
/// is the newer base), and `baseRefOid` when the clone has it. That is `fast-forward`; when the
/// candidates diverge or none exists, `unknown` with a detail, landed base the fork point (else the
/// first parent). Never `squash`.
///
/// The reviewed pair is the pull request's head commit and its merge base with the landed base.
public struct MergeMethodInference: Sendable {
    /// What the commit comparison concluded.
    private struct Reading {
        var method: MergeMethod
        var base: String?
        var detail: String?
    }

    let git: CorpusGit
    /// The clone's top-level directory.
    let root: String

    /// An inference in the clone at `root`.
    public init(git: CorpusGit, root: String) {
        self.git = git
        self.root = root
    }

    /// The pairs of `pullRequest`, or a ``CorpusError/missingInput(_:)`` naming the commit the clone
    /// lacks.
    public func infer(_ pullRequest: DrawnPullRequest) throws -> InferredPairs {
        let merge = pullRequest.mergeCommit
        guard git.commitExists(merge, in: root) else {
            throw CorpusError.missingInput("the merge commit \(merge) is not in the clone")
        }
        let parents = try git.parents(of: merge, in: root)
        guard let first = parents.first else {
            throw CorpusError.invalidInput("the merge commit \(merge) has no parent")
        }
        let pullHead = git.resolve(CorpusGit.pullRef(pullRequest.number), in: root)
        var method = MergeMethod.squash
        var base = first
        var detail: String?
        if let reading = fastForward(pullRequest, merge: merge, parents: parents, pullHead: pullHead) {
            method = reading.method
            base = reading.base ?? first
            detail = reading.detail
        } else if parents.count > 1 {
            method = .merge
        } else if pullRequest.commitCount > 1 {
            if let pullHead {
                let reading = try compare(merge: merge, firstParent: first, pullHead: pullHead)
                method = reading.method
                base = reading.base ?? first
                detail = reading.detail
            } else {
                method = .unknown
                detail = "\(pullRequest.commitCount) commits and no fetched pull ref, so a rebase cannot be "
                    + "told from a squash; the landed base is the first parent"
            }
        }
        let reviewedHead = pullHead == nil || !git.commitExists(pullRequest.headRefOid, in: root)
            ? nil : pullRequest.headRefOid
        return InferredPairs(
            method: method,
            landedBase: base,
            landedHead: merge,
            reviewedHead: reviewedHead,
            reviewedBase: reviewedHead.flatMap { git.mergeBase($0, base, in: root) },
            detail: detail
        )
    }

    /// The fast-forward reading, or nil when the merge commit is neither the pull request's head nor in
    /// the pull ref's history.
    private func fastForward(
        _ pullRequest: DrawnPullRequest, merge: String, parents: [String], pullHead: String?
    ) -> Reading? {
        let isHead = merge == pullRequest.headRefOid
        let inPullRef = pullHead.map { git.isAncestor(merge, of: $0, in: root) } ?? false
        guard isHead || inPullRef else {
            return nil
        }
        let tip = inPullRef ? pullHead ?? merge : merge
        let fork = git.resolve("\(tip)~\(max(pullRequest.commitCount, 1))", in: root)
        let recorded = git.resolve(pullRequest.baseRefOid, in: root)
        let candidates = Set([fork, parents.count > 1 ? parents[1] : nil, recorded].compactMap(\.self))
            .filter { $0 != merge && git.isAncestor($0, of: merge, in: root) }
            .sorted()
        let latest = candidates.filter { candidate in
            candidates.allSatisfy { $0 == candidate || git.isAncestor($0, of: candidate, in: root) }
        }
        let why = isHead ? "the merge commit is the pull request's head"
            : "the merge commit is in the pull request's history"
        if let base = latest.first {
            return Reading(
                method: .fastForward, base: base,
                detail: "fast-forward: \(why); the landed base is the default branch's commit before the push"
            )
        }
        let fallback = fork.flatMap { candidates.contains($0) ? $0 : nil }
        return Reading(
            method: .unknown, base: fallback,
            detail: "fast-forward: \(why), but the default branch's commit before the push cannot be told "
                + (candidates.isEmpty ? "(no candidate in the clone)" : "(the candidates diverge)")
                + "; the landed base is " + (fallback == nil ? "the first parent" : "the branch's fork point")
        )
    }

    /// Compares the landed first-parent commits with the pull request's own non-merge commits.
    private func compare(merge: String, firstParent: String, pullHead: String) throws -> Reading {
        guard let forkPoint = git.mergeBase(pullHead, firstParent, in: root) else {
            return Reading(
                method: .unknown, base: nil,
                detail: "the pull ref shares no history with the first parent; the landed base is the first parent"
            )
        }
        let own = try git.revList(["--reverse", "--no-merges", "\(forkPoint)..\(pullHead)"], in: root)
        guard own.count > 1 else {
            return Reading(method: .squash, base: nil, detail: nil)
        }
        let count = own.count
        var landed: [String] = []
        let base = git.resolve("\(merge)~\(count)", in: root)
        if let base {
            landed = try git.revList(["--first-parent", "--reverse", "\(base)..\(merge)"], in: root)
        }
        let identities = try git.commitIdentities(of: Array(Set(own + landed + [merge])).sorted(), in: root)
        let ownIdentities = own.map { identities[$0] }
        if let base, landed.count == count, !ownIdentities.contains(nil),
           landed.map({ identities[$0] }) == ownIdentities {
            let patches = try git.patchIDs(of: landed + own, in: root)
            let differing = zip(landed, own).count { patches[$0.0] != patches[$0.1] }
            let detail = differing == 0 ? nil
                : "\(differing) of \(count) rebased commits have another patch ID than the pull request's (their "
                    + "context changed in the rebase); matched by author, author time and subject"
            return Reading(method: .rebase, base: base, detail: detail)
        }
        guard let mergeIdentity = identities[merge], ownIdentities.contains(mergeIdentity) else {
            return Reading(method: .squash, base: nil, detail: nil)
        }
        return Reading(
            method: .unknown, base: nil,
            detail: "the merge commit matches one of the pull request's \(count) commits by author, author time and "
                + "subject, but the \(count) landed commits do not match them in order; the landed base is the "
                + "first parent"
        )
    }
}
