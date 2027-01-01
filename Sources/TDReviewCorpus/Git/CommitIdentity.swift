/// What a rebase keeps of a commit and a squash does not: its author's email, its author time and its
/// subject line. ``MergeMethodInference`` matches landed commits to a pull request's own by it.
struct CommitIdentity: Hashable, Sendable {
    /// The author's email (`%ae`).
    var authorEmail: String
    /// The author time, seconds since the epoch (`%at`).
    var authorTime: String
    /// The subject line (`%s`).
    var subject: String
}
