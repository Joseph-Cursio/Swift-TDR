import TDReviewCore

/// D9 (#48): two targets between which a test may have moved with its text unchanged.
struct TargetMove: Hashable {
    var from: String
    var to: String

    /// The moves that `base` and `head` suggest: a body at a key only base has, and at one in another target that only
    /// head has. ``TestMatcher`` may match fewer.
    static func all(base: [InventoryEntry], head: [InventoryEntry]) -> Set<Self> {
        let gone = Dictionary(grouping: only(in: base, notIn: head), by: \.bodyHash)
        guard !gone.isEmpty else { return [] }
        var moves: Set<Self> = []
        for entry in only(in: head, notIn: base) {
            for former in gone[entry.bodyHash] ?? [] where former.key.module != entry.key.module {
                moves.insert(Self(from: former.key.module, to: entry.key.module))
            }
        }
        return moves
    }

    private static func only(in entries: [InventoryEntry], notIn others: [InventoryEntry]) -> [InventoryEntry] {
        let keys = Set(others.map(\.key))
        return entries.filter { !$0.isEmptyBody && !keys.contains($0.key) }
    }
}
