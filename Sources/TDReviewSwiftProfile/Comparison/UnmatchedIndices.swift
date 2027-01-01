/// D12: the indices of both sides that have no partner yet, in order (``AssertionMatching``).
struct UnmatchedIndices {
    var base: [Int]
    var head: [Int]

    /// Takes out each one left of the base with the first left of the head that `isMatch` accepts.
    mutating func match(where isMatch: (Int, Int) -> Bool) -> [(base: Int, head: Int)] {
        var found: [(base: Int, head: Int)] = []
        var rest: [Int] = []
        for old in base {
            if let position = head.firstIndex(where: { isMatch(old, $0) }) {
                found.append((old, head.remove(at: position)))
            } else {
                rest.append(old)
            }
        }
        base = rest
        return found
    }

    /// Takes out as many as can be matched: one that has a partner gets another where that lets one more in.
    mutating func matchMost(where isMatch: (Int, Int) -> Bool) {
        let candidates = Dictionary(uniqueKeysWithValues: base.map { old in (old, head.filter { isMatch(old, $0) }) })
        var partners: [Int: Int] = [:]
        func findsPartner(_ old: Int, tried: inout Set<Int>) -> Bool {
            for new in candidates[old] ?? [] where tried.insert(new).inserted {
                if let holder = partners[new], !findsPartner(holder, tried: &tried) {
                    continue
                }
                partners[new] = old
                return true
            }
            return false
        }
        for old in base {
            var tried: Set<Int> = []
            _ = findsPartner(old, tried: &tried)
        }
        let matched = Set(partners.values)
        base.removeAll(where: matched.contains)
        head.removeAll { partners[$0] != nil }
    }
}
