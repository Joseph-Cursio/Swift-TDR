/// The outcome of screening one drawn pull request.
public enum ScreenStatus: String, Codable, CaseIterable, Hashable, Sendable {
    /// The static screen ran on the landed pair.
    case screened
    /// Neither side of the landed pair has `Package.swift` at the root (D23).
    case noManifest = "no-manifest"
    /// The clone, the merge commit or a commit the landed pair needs is missing (run `corpus fetch`).
    case missingCommit = "missing-commit"
    /// git or the screen failed; `detail` says how.
    case error
}
