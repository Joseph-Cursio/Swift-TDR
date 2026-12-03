/// §13.3's "ordinary merged PRs", as the corpus defines them: merged (`mergedAt` set, never inferred
/// from a merge commit), into the repository's default branch at frame time, not opened by a bot,
/// not a GitHub-generated revert, with a merge commit, merged inside the window. The window is
/// checked by ``PullRequestEnumerator``; out-of-window pull requests are only counted.
public enum OrdinaryRules {
    /// A bot when GitHub types the author `Bot` or the login ends `[bot]`; a ghost when there is no
    /// author (a deleted account); a user otherwise.
    public static func authorKind(of author: [String: String]?) -> AuthorKind {
        guard let author else {
            return .ghost
        }
        if author["__typename"] == "Bot" || (author["login"] ?? "").hasSuffix("[bot]") {
            return .bot
        }
        return .user
    }

    /// The first exclusion that applies, in the order bot, revert, retired-base-branch or
    /// not-default-branch, no-merge-commit; nil for an ordinary pull request. A base other than the
    /// frame-time default branch is `retired-base-branch` when that branch no longer exists (a default
    /// branch renamed inside the window lands here), else `not-default-branch`.
    public static func exclusion(of node: PullRequestNode, defaultBranch: String) -> PullRequestExclusion? {
        if authorKind(of: node.author) == .bot {
            return .bot
        }
        if node.title.hasPrefix("Revert \"") {
            return .revert
        }
        if node.baseRefName != defaultBranch {
            return node.baseRef == nil ? .retiredBaseBranch : .notDefaultBranch
        }
        return node.mergeCommit == nil ? .noMergeCommit : nil
    }
}
