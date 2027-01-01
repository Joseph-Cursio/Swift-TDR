/// `ledger.json`: every draw, in creation order. Later draws exclude the pull requests of earlier
/// ones, so draws are disjoint by pull request (§13.3).
public struct Ledger: Codable, Hashable, Sendable {
    /// The draws in creation order.
    public var draws: [LedgerEntry]

    /// A ledger of `draws`.
    public init(draws: [LedgerEntry] = []) {
        self.draws = draws
    }
}
