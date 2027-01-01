import TDReviewCore

/// D13: the locals that stand for single literals when a name is kept and its literal isn't. The list of input
/// literals can stay the same then (`a = 1, b = 2` → `b = 1, c = 2`), so what the uses read decides.
///
/// Only names with one binding at each revision count: blocks that reuse a name pair as they always did.
struct MovedLiterals {
    /// The literal locals that moved to another name with their uses, base id → head id.
    private(set) var pairs: [Int: Int] = [:]
    /// A use reads another literal than it did.
    private(set) var changesReads = false
    /// So it does, and not only because lists gained elements (E148).
    private(set) var swapsReads = false

    /// `baseReads` and `headReads` are ``BodyFacts/literalReads``.
    init(base: [PairingCandidate], head: [PairingCandidate], baseReads: [Int], headReads: [Int]) {
        let (old, new) = (Self.literals(base), Self.literals(head))
        let kept = old.compactMap { name, binding in new[name].map { (old: binding, new: $0) } }
            .filter { $0.old.value != $0.new.value }
        guard !kept.isEmpty else {
            return
        }
        let (oldReads, newReads) = (Self.values(baseReads, of: base), Self.values(headReads, of: head))
        guard Self.isWithin(oldReads, newReads) || Self.isWithin(newReads, oldReads) else {
            changesReads = true
            swapsReads = !kept.allSatisfy { Self.isExtended($0.old.value, to: $0.new.value) }
            return
        }
        let lost = old.values.filter { new[$0.fact.name]?.value != $0.value }.sorted { $0.fact.id < $1.fact.id }
        var gained = new.values.filter { old[$0.fact.name]?.value != $0.value }.sorted { $0.fact.id < $1.fact.id }
        for binding in lost {
            if let position = gained.firstIndex(where: binding.hasMoved) {
                pairs[binding.fact.id] = gained.remove(at: position).fact.id
            }
        }
        // A kept name whose old value is gone, or whose new one no local had, has another input: nothing moved.
        let moved = Set(pairs.values)
        if !kept.allSatisfy({ pairs[$0.old.fact.id] != nil && moved.contains($0.new.fact.id) }) {
            pairs = [:]
        }
    }

    /// The literal locals by name, without those whose name another binding has too.
    private static func literals(_ candidates: [PairingCandidate]) -> [String: PairingCandidate] {
        Dictionary(grouping: candidates, by: \.fact.name).compactMapValues { bindings in
            bindings.count == 1 && bindings[0].isLiteral ? bindings[0] : nil
        }
    }

    /// `[1, 2]` → `[1, 2, 3]`: a list that keeps its elements reads all that it did (E148).
    private static func isExtended(_ old: String?, to new: String?) -> Bool {
        guard let old, let new, old.hasPrefix("["), new.hasPrefix("[") else { return false }
        func elements(_ list: String) -> [String] {
            list.dropFirst().dropLast().split(separator: ",").map { $0.filter { $0 != " " } }
        }
        return isWithin(elements(old), elements(new))
    }

    private static func values(_ reads: [Int], of candidates: [PairingCandidate]) -> [String?] {
        reads.map { id in candidates.first { $0.fact.id == id }?.value }
    }

    /// `shorter` is `longer` with some elements left out: a use added, removed or written out as its literal is
    /// no other value.
    private static func isWithin(_ shorter: [String?], _ longer: [String?]) -> Bool {
        var rest = shorter[...]
        for value in longer where value == rest.first {
            rest.removeFirst()
        }
        return rest.isEmpty
    }
}
