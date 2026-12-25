import RevidCore

/// D12: which pairs by name don't stand for the same thing.
extension LocalBindingPairing {
    /// The pairs of one name whose values call other functions of the package: `validate(s)` → `lint(s)`, with
    /// both declared at both revisions, so neither is the other renamed (``PackageDeclarations``).
    func otherFunctions(in pairs: [Int: Int], declarations: PackageDeclarations) -> [Int: Int] {
        pairs.filter { baseID, headID in
            guard let old = base[baseID], let new = head[headID], old.name == new.name,
                  Self.isComputed(old), Self.isComputed(new) else {
                return false
            }
            let (oldNames, newNames) = (CalledNames(of: baseID, in: base), CalledNames(of: headID, in: head))
            return declarations.haveBoth(oldNames.subtracting(newNames), newNames.subtracting(oldNames))
        }
    }

    /// The pairs of one name computed from re-pointed locals that aren't the same ones at both revisions:
    /// `merge(a, b)`, where `a` and `b` swapped their values. A value computed from none at one of the revisions is a
    /// new initializer, which keeps the pair.
    func otherValues(in pairs: [Int: Int]) -> [Int: Int] {
        guard !baseRepointed.isEmpty, !headRepointed.isEmpty else {
            return [:]
        }
        return pairs.filter { baseID, headID in
            guard let old = base[baseID], let new = head[headID], old.name == new.name else {
                return false
            }
            let (oldReferents, newReferents) = (referents(of: old, side: .base), referents(of: new, side: .head))
            return !oldReferents.isEmpty && !newReferents.isEmpty && oldReferents != newReferents
        }
    }

    private func referents(of binding: LocalBindingFact, side: Side) -> [String] {
        var seen: Set<String> = []
        return repointedReferents(in: binding.inlineForm ?? "", side: side).filter { seen.insert($0).inserted }
    }

    /// A pattern binding, a nested function and a closure parameter are read elsewhere.
    private static func isComputed(_ binding: LocalBindingFact) -> Bool {
        [.initializer, .destructured, .forIn].contains(binding.kind)
    }
}
