import RevidCore

/// E139: the functions holding an assertion that the head test calls under another name than the base test did, with
/// the same declaration but for the name. Their calls then read as if nothing had been renamed.
struct RenamedFunctions {
    /// The name at base, by the name at head.
    private let oldNames: [String: String]

    init(base: InventoryEntry, head: InventoryEntry) {
        let old = base.fold?.assertingFunctions ?? [:]
        let new = head.fold?.assertingFunctions ?? [:]
        var names: [String: String] = [:]
        for (name, function) in new where old[name] == nil {
            let same = old.keys.sorted().filter { new[$0] == nil && old[$0]?.textHash == function.textHash }
            names[name] = same.count == 1 ? same[0] : nil
        }
        oldNames = names
    }

    func restored(_ fact: AssertionFact) -> AssertionFact {
        guard fact.relation == AssertionPairComparison.helperCallRelation, let name = oldNames[fact.kind] else {
            return fact
        }
        var restored = fact
        restored.kind = name
        // The callee comes first: `name ( … )`, `self . name ( … )`.
        if let callee = fact.subject.firstRange(of: fact.kind) {
            restored.subject.replaceSubrange(callee, with: name)
        }
        return restored
    }
}
