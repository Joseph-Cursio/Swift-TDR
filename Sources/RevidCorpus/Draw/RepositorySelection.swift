/// A draw's first stage: the first m repositories of the split by rank hash.
public struct RepositorySelection: Hashable, Sendable {
    /// Eligible repositories in the split (M).
    public var reposInSplit: Int
    /// The selected repositories, in rank order.
    public var selected: [RankedRepository]
}
