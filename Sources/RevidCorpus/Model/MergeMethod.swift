/// How a pull request landed, inferred from its merge commit (`corpus screen`).
public enum MergeMethod: String, Codable, CaseIterable, Hashable, Sendable {
    /// A merge commit with two parents; the landed base is its first parent.
    case merge
    /// One parent and not a verified rebase; the landed base is the first parent. A one-commit
    /// pull request lands the same pair either way, so it reads as a squash.
    case squash
    /// The last of c rebased commits that match the pull request's c own commits in order by author
    /// email, author time and subject; the landed base is `merge~c`.
    case rebase
    /// The merge commit is the pull request's head or in its history: the branch was pushed to the
    /// default branch as it was, and no commit was created. The landed base is the default branch's
    /// commit before the push (see ``MergeMethodInference``).
    case fastForward = "fast-forward"
    /// The commits could not tell the method (more than one commit and no fetched pull-request head
    /// to compare with, a partial match, or a fast-forward whose base is ambiguous); the landed base is
    /// the first parent (a fast-forward's fork point), and the screen's detail says why.
    case unknown
}
