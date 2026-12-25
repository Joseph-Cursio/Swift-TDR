/// D12: bindings that share a name but don't stand for the same thing, so they are not paired by it: base id → head
/// id.
struct SplitPairs {
    private var pairs: [Int: Int] = [:]
    /// Head id → base id.
    private var bases: [Int: Int] = [:]

    var isEmpty: Bool { pairs.isEmpty }
    var baseIDs: Set<Int> { Set(pairs.keys) }
    var headIDs: Set<Int> { Set(pairs.values) }

    func contains(base id: Int) -> Bool {
        pairs[id] != nil
    }

    mutating func formUnion(_ other: [Int: Int]) {
        for (baseID, headID) in other {
            pairs[baseID] = headID
            bases[headID] = baseID
        }
    }

    /// One spelling for both bindings of a pair, or `nil` for a binding in none.
    func label(of id: Int, side: LocalBindingPairing.Side) -> String? {
        let baseID = side == .base ? pairs[id].map { _ in id } : bases[id]
        return baseID.map { "⟨S\($0)⟩" }
    }
}
