import TDReviewCore

/// D12: which pairs by name don't stand for the same thing.
extension LocalBindingPairing {
    /// The pairs of one name whose values call other functions of the package: `validate(s)` → `lint(s)`, with
    /// both declared at both revisions, so neither is the other renamed (``PackageDeclarations``).
    func otherFunctions(in pairs: [Int: Int], declarations: PackageDeclarations) -> [Int: Int] {
        func definitions(_ bindings: [Int: LocalBindingFact]) -> [Int: [String?]] {
            bindings.mapValues { [$0.name, $0.definition] }
        }
        // Most edits leave every definition as it was.
        guard definitions(base) != definitions(head) else {
            return [:]
        }
        let (baseNames, headNames) = (CalledNames.all(in: base), CalledNames.all(in: head))
        return pairs.filter { baseID, headID in
            guard let old = base[baseID], let new = head[headID], old.name == new.name,
                  Self.isComputed(old), Self.isComputed(new),
                  let oldNames = baseNames[baseID], let newNames = headNames[headID] else {
                return false
            }
            return replacement(of: oldNames, by: newNames, declarations: declarations) != nil
        }
    }

    /// What was replaced when a value that named `old` names `new`: a function, member or type by another, or a
    /// property of the suite or a global by another (``PackageDeclarations/replacement(of:by:)``).
    func replacement(
        of old: CalledNames, by new: CalledNames, declarations: PackageDeclarations
    ) -> NameReplacement? {
        let (removed, added) = (old.subtracting(new), new.subtracting(old))
        return declarations.replacement(
            of: removed.called(except: allParameters), by: added.called(except: allParameters)
        )
            ?? declarations.replacement(
                of: removed.values(except: allParameters), by: added.values(except: allParameters)
            )
    }

    /// The pairs of one name whose values are one expression of other locals: `f(a)` → `f(b)`, with both `a` and `b`
    /// in both versions.
    func otherVariables(in pairs: [Int: Int]) -> [Int: Int] {
        pairs.filter { baseID, headID in
            guard let old = base[baseID], let new = head[headID], old.name == new.name,
                  Self.isComputed(old), Self.isComputed(new),
                  let before = rewrittenDefinition(of: old, side: .base),
                  let after = rewrittenDefinition(of: new, side: .head) else {
                return false
            }
            return variableReplacement(from: before, to: after) != nil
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
