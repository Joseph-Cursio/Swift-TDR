/// The integers a drawn pull request's inclusion probability is computed from under two-stage
/// sampling: (repos drawn / repos in split) × (PRs drawn in repo / PRs available in repo).
public struct InclusionIntegers: Codable, Hashable, Sendable {
    /// Repositories drawn (stage one).
    public var reposDrawn: Int
    /// Eligible repositories in the split.
    public var reposInSplit: Int
    /// Pull requests drawn from this repository (stage two).
    public var prsDrawnInRepo: Int
    /// Ordinary pull requests of this repository not in an earlier draw.
    public var prsAvailableInRepo: Int
}
