/// An eligible repository of a split with its draw rank hash.
public struct RankedRepository: Hashable, Sendable {
    /// The repository's `databaseId`.
    public var databaseId: Int
    /// Its `owner/name` in the frame.
    public var nameWithOwner: String
    /// ``RankHash/repository(seed:databaseId:)``.
    public var rankHash: String
}
