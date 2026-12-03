/// Why an in-window merged pull request is not ordinary (§13.3's "ordinary merged PRs").
public enum PullRequestExclusion: String, Codable, CaseIterable, Hashable, Sendable {
    /// Opened by a bot.
    case bot
    /// A GitHub-generated revert (its title begins `Revert "`).
    case revert
    /// Merged into a branch other than the repository's default branch at frame time.
    case notDefaultBranch = "not-default-branch"
    /// Merged into a branch, other than the frame-time default branch, that no longer exists: deleted,
    /// or a default branch renamed since (GitHub keeps a merged pull request's old base name). Excluded
    /// on purpose and counted, so the bias toward pull requests merged after a rename is visible.
    case retiredBaseBranch = "retired-base-branch"
    /// GitHub records no merge commit.
    case noMergeCommit = "no-merge-commit"
}
