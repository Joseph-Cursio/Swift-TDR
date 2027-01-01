/// The ledger's operations. Draws are appended in creation order and never removed; an opened draw
/// stays opened (§13.3: an opened evaluation draw is never re-drawn).
public extension Ledger {
    /// The entry named `name`.
    func entry(named name: String) -> LedgerEntry? {
        draws.first { $0.name == name }
    }

    /// The entries created before `name`'s (all of them when there is no such entry).
    func entries(before name: String) -> [LedgerEntry] {
        guard let index = draws.firstIndex(where: { $0.name == name }) else {
            return draws
        }
        return Array(draws[..<index])
    }

    /// The ledger with `entry` appended; a name already present throws ``CorpusError/refusal(_:)``.
    func appending(_ entry: LedgerEntry) throws -> Self {
        guard self.entry(named: entry.name) == nil else {
            throw CorpusError.refusal("a draw named \(entry.name) already exists")
        }
        return Self(draws: draws + [entry])
    }

    /// The ledger with `name` opened by `revidCommit` and the TD-Review binary of SHA-256 `tdReviewBinary`; a
    /// draw already opened keeps its first commit and binary.
    func opening(_ name: String, revidCommit: String, tdReviewBinary: String? = nil) throws -> Self {
        guard let index = draws.firstIndex(where: { $0.name == name }) else {
            throw CorpusError.missingInput("the ledger has no draw named \(name)")
        }
        var ledger = self
        if !ledger.draws[index].opened {
            ledger.draws[index].opened = true
            ledger.draws[index].openedRevidCommit = revidCommit
            ledger.draws[index].openedRevidBinary = tdReviewBinary
        }
        return ledger
    }
}
