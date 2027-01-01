/// The D6 pass: which removed tests are still in head as an undiscovered function (CL-5).
///
/// Runs after the key pass and the identical-body pass (D6 matching order), so a pure rename
/// is never read as Silenced. A head candidate that was already an undiscovered function at
/// base, with the same key and body hash, is not evidence: an old helper that merely
/// contains the test's name says nothing about the test (D6).
enum NoLongerDiscoverableMatcher {
    /// How a removed test relates to an undiscovered head function (D6), strongest first.
    private enum Relation: Int, Comparable {
        case identicalBody
        case sameName
        case nameWithoutTestPrefix
        case nameContained

        static func < (lhs: Self, rhs: Self) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    /// One related (base test, undiscovered candidate) pair, ordered for greedy assignment (D6).
    private struct Pairing: Comparable {
        var relation: Relation
        var nameLength: Int
        var baseIndex: Int
        var candidateIndex: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            if lhs.relation != rhs.relation { return lhs.relation < rhs.relation }
            if lhs.nameLength != rhs.nameLength { return lhs.nameLength > rhs.nameLength }
            if lhs.baseIndex != rhs.baseIndex { return lhs.baseIndex < rhs.baseIndex }
            return lhs.candidateIndex < rhs.candidateIndex
        }
    }

    /// An undiscovered function's identity across revisions (D6): same key, same body hash.
    private struct CandidateIdentity: Hashable {
        var key: TestKey
        var bodyHash: String
    }

    /// D6, CL-5: the indices of `base` that become Silenced, each with the head function when its body is the
    /// test's own (E142). Each test and each candidate is
    /// used once. Assignment is greedy over every related pair: the strongest relation first,
    /// then the longer (more specific) base name, then key order.
    static func silenced(
        of base: [InventoryEntry],
        baseUndiscovered: [UndiscoveredFunction],
        headUndiscovered: [UndiscoveredFunction]
    ) -> [Int: TestKey?] {
        let candidates = newCandidates(base: baseUndiscovered, head: headUndiscovered)
        var related: [Pairing] = []
        for (baseIndex, entry) in base.enumerated() {
            for (candidateIndex, candidate) in candidates.enumerated() {
                guard let relation = relation(of: entry, to: candidate) else { continue }
                related.append(Pairing(
                    relation: relation,
                    nameLength: entry.key.name.count,
                    baseIndex: baseIndex,
                    candidateIndex: candidateIndex
                ))
            }
        }
        var silenced: [Int: TestKey?] = [:]
        var usedCandidates = Set<Int>()
        for pairing in related.sorted() {
            guard silenced[pairing.baseIndex] == nil, !usedCandidates.contains(pairing.candidateIndex) else {
                continue
            }
            let isSameBody = pairing.relation == .identicalBody
            silenced[pairing.baseIndex] = .some(isSameBody ? candidates[pairing.candidateIndex].key : nil)
            usedCandidates.insert(pairing.candidateIndex)
        }
        return silenced
    }

    /// D6: head candidates, sorted, minus one occurrence per base candidate with the same key
    /// and body hash (present unchanged at base, so not evidence of anything).
    private static func newCandidates(
        base: [UndiscoveredFunction],
        head: [UndiscoveredFunction]
    ) -> [UndiscoveredFunction] {
        var unchanged: [CandidateIdentity: Int] = [:]
        for function in base {
            unchanged[CandidateIdentity(key: function.key, bodyHash: function.bodyHash), default: 0] += 1
        }
        var result: [UndiscoveredFunction] = []
        for function in head.sorted(by: precedes) {
            let identity = CandidateIdentity(key: function.key, bodyHash: function.bodyHash)
            if let count = unchanged[identity], count > 0 {
                unchanged[identity] = count - 1
            } else {
                result.append(function)
            }
        }
        return result
    }

    /// A total order on candidates: key, then file, then body hash (NFR-1).
    private static func precedes(_ lhs: UndiscoveredFunction, _ rhs: UndiscoveredFunction) -> Bool {
        if lhs.key != rhs.key { return TestMatcher.keyPrecedes(lhs.key, rhs.key) }
        if lhs.file != rhs.file { return lhs.file < rhs.file }
        if lhs.bodyHash != rhs.bodyHash { return lhs.bodyHash < rhs.bodyHash }
        return !lhs.isEmptyBody && rhs.isEmptyBody
    }

    /// D6: identical non-empty body, or a related name: the same name; the base name
    /// without its leading `test`, ignoring case; or a candidate name containing the base
    /// name, ignoring case (`DISABLED_testFoo`, `xtestFoo`), unless it only continues a `test` name (`testFooData`).
    private static func relation(of entry: InventoryEntry, to candidate: UndiscoveredFunction) -> Relation? {
        guard candidate.key.module == entry.key.module, candidate.key.suitePath == entry.key.suitePath else {
            return nil
        }
        if !entry.isEmptyBody, !candidate.isEmptyBody, candidate.bodyHash == entry.bodyHash {
            return .identicalBody
        }
        let baseName = entry.key.name
        let candidateName = candidate.key.name
        if candidateName == baseName { return .sameName }
        let lowerBase = baseName.lowercased()
        let lowerCandidate = candidateName.lowercased()
        if lowerBase.hasPrefix("test"), lowerBase.count > 4, String(lowerBase.dropFirst(4)) == lowerCandidate {
            return .nameWithoutTestPrefix
        }
        // Test names share their start: a helper `testLoadFixture` says nothing about a deleted `testLoad` (E130).
        let isLongerTestName = baseName.hasPrefix("test") && lowerCandidate.hasPrefix(lowerBase)
            && lowerCandidate != lowerBase
        return lowerCandidate.contains(lowerBase) && !isLongerTestName ? .nameContained : nil
    }
}
