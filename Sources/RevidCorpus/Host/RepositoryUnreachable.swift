/// ``PullRequestEnumerator`` could not enumerate a frame repository because GitHub no longer resolves
/// it to the frame's `databaseId` or refuses access to it. Only these answers raise it; every transport,
/// decoding or other GraphQL error stays a ``CorpusError/host(_:)``, so a transient failure is never recorded as a gone
/// repository.
public struct RepositoryUnreachable: Error, Hashable, Sendable, CustomStringConvertible {
    /// Why.
    public var reason: PullRequestUnavailability
    /// GitHub's message, or the `databaseId` the name now resolves to.
    public var detail: String

    /// An error of `reason` with `detail`.
    public init(reason: PullRequestUnavailability, detail: String) {
        self.reason = reason
        self.detail = detail
    }

    /// The reason and the detail.
    public var description: String {
        "\(reason.rawValue): \(detail)"
    }
}
