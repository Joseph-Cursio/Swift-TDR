/// What `corpus fetch` did for one drawn repository.
public struct FetchedRepository: Codable, Hashable, Sendable {
    /// How the clone was brought up to date.
    public enum Action: String, Codable, CaseIterable, Hashable, Sendable {
        /// A new full clone.
        case cloned
        /// An existing clone, fetched.
        case fetched
        /// Cloning or fetching failed; `detail` says how.
        case failed
    }

    /// The repository's `databaseId`, also its clone's directory name.
    public var databaseId: Int
    /// Its `owner/name` in the draw.
    public var nameWithOwner: String
    /// What happened to its clone.
    public var action: Action
    /// git's message when the clone or fetch failed, or could not update every branch.
    public var detail: String?
    /// Its drawn pull requests, by number.
    public var pullRequests: [FetchedPullRequest]
}
