/// What one alias of a frame batch query answered.
enum RepositoryLookup: Hashable, Sendable {
    /// The repository.
    case found(RepositoryNode)
    /// A null alias with a `NOT_FOUND` error (or a URL that does not parse, never queried).
    case notFound
    /// A null alias with a `FORBIDDEN` error: GitHub resolves it but refuses access.
    case inaccessible
}
