import TDReviewCore

/// D12: a local binding before any is paired, with what it stands for.
struct PairingCandidate {
    var fact: LocalBindingFact
    /// The pairing definition (literals masked), with every other local inlined.
    var definition: String?
    /// The inline form (literals kept), with every other local inlined.
    var value: String?

    /// The binding stands for one literal, and nothing changes it.
    var isLiteral: Bool {
        fact.isLiteral && !fact.isReassigned
    }

    func sharesName(with other: Self) -> Bool {
        fact.name == other.fact.name && fact.kind.pairingGroup == other.fact.kind.pairingGroup
    }

    func sharesDefinition(with other: Self) -> Bool {
        definition != nil && definition == other.definition
    }

    /// `head` has the value this base binding had, under another name.
    func hasMoved(to head: Self) -> Bool {
        fact.name != head.fact.name && fact.kind.pairingGroup == head.fact.kind.pairingGroup
            && [.initializer, .destructured, .forIn].contains(fact.kind)
            && value != nil && value == head.value
    }

    /// One of the two values is computed from the other.
    func isDerived(from other: Self) -> Bool {
        let (own, others) = (" \(value ?? "") ", " \(other.value ?? "") ")
        return own.contains(others) || others.contains(own)
    }
}
