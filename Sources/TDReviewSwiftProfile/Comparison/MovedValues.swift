import TDReviewCore

/// D12: the values that changed names between the base and head versions of one test, decided from
/// all the bindings at once, so declaration order does not matter.
struct MovedValues {
    /// The base bindings whose value no head binding of their name keeps.
    let lost: [PairingCandidate]
    /// The head bindings that keep the value of no base binding of their name.
    let gained: [PairingCandidate]

    /// Each head binding keeps the value of one base binding at most, those in the same order first, so
    /// that a block that didn't change doesn't stand for another with the same names that did.
    init(base: [PairingCandidate], head: [PairingCandidate]) {
        func keeps(_ new: PairingCandidate, _ old: PairingCandidate) -> Bool {
            old.sharesName(with: new) && old.value == new.value
        }
        let kept = InOrderMatching.pairs(base.count, head.count) { keeps(head[$1], base[$0]) }
        let keptInHead = Set(kept.values)
        var removed = base.indices.filter { kept[$0] == nil }.map { base[$0] }
        var added = head.indices.filter { !keptInHead.contains($0) }.map { head[$0] }
        removed.removeAll { old in
            guard let position = added.firstIndex(where: { keeps($0, old) }) else {
                return false
            }
            added.remove(at: position)
            return true
        }
        lost = removed
        gained = added
    }

    /// The re-pointed names, each with the name its new value came from.
    var repointedNames: Set<String> {
        var names: Set<String> = []
        for binding in lost {
            if let match = gained.first(where: binding.sharesName),
               let owner = lost.first(where: { $0.hasMoved(to: match) }),
               isRepointed(binding, to: match) {
                names.formUnion([binding.fact.name, owner.fact.name])
            }
        }
        return names
    }

    /// `match`, the head binding of the name of `binding`, has a value another base local lost. That
    /// is a re-pointed name when the old values moved on too. When they are gone, it is one only if
    /// nothing plainer explains it: values that differ in literals, or a new literal, are an input
    /// change (D13), and of two values computed one from the other, a step was dropped or merged.
    private func isRepointed(_ binding: PairingCandidate, to match: PairingCandidate) -> Bool {
        if binding.isLiteral, match.isLiteral {
            return false
        }
        return movesOn(from: binding)
            || !(binding.sharesDefinition(with: match) || match.isLiteral || binding.isDerived(from: match))
    }

    /// The value of `binding` is in the head under another name, and so is the value that name had,
    /// and so on, back to `binding` (a swap) or to a name the base lacks (a chain of renames).
    private func movesOn(from binding: PairingCandidate) -> Bool {
        var current = binding
        var seen: Set<Int> = []
        while seen.insert(current.fact.id).inserted {
            guard let target = gained.first(where: current.hasMoved) else {
                return false
            }
            guard let displaced = lost.first(where: target.sharesName) else {
                return true
            }
            current = displaced
        }
        return true
    }
}
