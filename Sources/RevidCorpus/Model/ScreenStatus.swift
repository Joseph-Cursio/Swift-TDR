/// The outcome of screening one drawn pull request.
public enum ScreenStatus: String, Codable, CaseIterable, Hashable, Sendable {
    /// The static screen ran on the landed pair.
    case screened
    /// Neither side of the landed pair has `Package.swift` at the root (D23).
    case noManifest = "no-manifest"
    /// The clone does not have the merge commit, and neither does the remote (`corpus fetch` asked).
    case missingCommit = "missing-commit"
    /// There is no clone, or it lacks the merge commit or the pull ref and no `corpus fetch` got an answer
    /// for them: a fact about the fetch, not about the pull request (run `corpus fetch` again).
    case notFetched = "not-fetched"
    /// git or the screen failed; `detail` says how.
    case error
}
