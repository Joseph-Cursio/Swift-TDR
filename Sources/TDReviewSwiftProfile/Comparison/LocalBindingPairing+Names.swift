import TDReviewCore

/// D12: pairing by name, and the names it refuses.
extension LocalBindingPairing {
    /// The pairs found by name, base id → head id.
    struct NamePairs {
        var pairs: [Int: Int] = [:]
        /// The names that no longer stand for what they stood for (``MovedValues/repointedNames``).
        var repointed: Set<String> = []
        /// D13: a use reads another literal than it did (``MovedLiterals/changesReads``).
        var changesLiteralReads = false
        var swapsLiteralReads = false
    }

    /// D12: pairs by name. First, where a name is re-pointed or literals moved with their uses, the bindings
    /// with one value; then the bindings of one name with one definition; then those of one name in declaration
    /// order, unless either has mutations.
    func pairingByName(
        base baseFacts: [LocalBindingFact],
        head headFacts: [LocalBindingFact],
        literalReads: (base: [Int], head: [Int])
    ) -> NamePairs {
        let base = candidates(baseFacts, side: .base)
        var head = candidates(headFacts, side: .head)
        let moved = MovedValues(base: base, head: head)
        let literals = MovedLiterals(
            base: base, head: head, baseReads: literalReads.base, headReads: literalReads.head
        )
        var result = NamePairs(
            pairs: literals.pairs,
            repointed: moved.repointedNames,
            changesLiteralReads: literals.changesReads,
            swapsLiteralReads: literals.swapsReads
        )
        let taken = Set(literals.pairs.values)
        head.removeAll { taken.contains($0.fact.id) }
        func pair(_ bindings: [PairingCandidate], where matches: (PairingCandidate, PairingCandidate) -> Bool) {
            for binding in bindings where result.pairs[binding.fact.id] == nil {
                if let position = head.firstIndex(where: { matches(binding, $0) }) {
                    result.pairs[binding.fact.id] = head.remove(at: position).fact.id
                }
            }
        }
        // Only to a binding that gained the value: another may have had it all along.
        let gained = Set(moved.gained.map(\.fact.id))
        pair(moved.lost.filter { result.repointed.contains($0.fact.name) }) { binding, candidate in
            gained.contains(candidate.fact.id) && binding.hasMoved(to: candidate)
        }
        pair(base) { $0.sharesName(with: $1) && $0.sharesDefinition(with: $1) }
        pair(base) { $0.sharesName(with: $1) && !$0.fact.isReassigned && !$1.fact.isReassigned }
        return result
    }

    private func candidates(_ bindings: [LocalBindingFact], side: Side) -> [PairingCandidate] {
        bindings.filter { $0.kind != .closureParameter }.map { binding in
            PairingCandidate(
                fact: binding,
                definition: unpairedText(of: binding, side: side, masked: true),
                value: unpairedText(of: binding, side: side, masked: false)
            )
        }
    }
}
