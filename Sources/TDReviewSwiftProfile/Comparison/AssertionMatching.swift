import TDReviewCore

/// D12: which assertion of one version is which of the other. Two that are the same cancel. The rest are paired as old
/// and new, those that check one thing first, and what is then left over was removed or added.
struct AssertionMatching {
    /// The pairs that differ, in the base's order.
    let pairs: [(base: ComparedAssertion, head: ComparedAssertion)]
    let removed: [ComparedAssertion]
    let added: [ComparedAssertion]

    init(base: [ComparedAssertion], head: [ComparedAssertion], subjects: SubjectComparison) {
        let (old, new) = (base.map(AssertionSignature.init), head.map(AssertionSignature.init))
        func isSameSubject(_ first: Int, _ second: Int) -> Bool {
            let subject = base[first].fact.subject
            return !subject.isEmpty && subject == head[second].fact.subject
        }
        var left = UnmatchedIndices(base: Array(base.indices), head: Array(head.indices))
        // Those that are the same. Of two with one signature, first those with one subject or the same names in it,
        // then as many as can be paired with no finding, so that the order never decides. Last, those that only read
        // alike.
        _ = left.match { old[$0] == new[$1] && base[$0].fact.subject == head[$1].fact.subject }
        _ = left.match { old[$0] == new[$1] && subjects.isSameCheck(base[$0], head[$1]) }
        left.matchMost { old[$0] == new[$1] && subjects.finding(base[$0], head[$1]) == nil }
        _ = left.match { AssertionSignature.readAlike(base[$0], head[$1]) }

        var found: [(base: Int, head: Int)] = []
        // Where a check may have moved into a call that isn't read (E139), only the place says which one.
        if !left.base.contains(where: { AssertionPairComparison.isUnread(base[$0].fact) }),
           !left.head.contains(where: { AssertionPairComparison.isUnread(head[$0].fact) }) {
            found += left.match { isSameSubject($0, $1) && old[$0].expected == new[$1].expected }
            found += left.match(where: isSameSubject)
            found += left.match { subjects.isSameCheck(base[$0], head[$1]) }
            found += left.match { old[$0] == new[$1] }
        }
        let rest = min(left.base.count, left.head.count)
        found += zip(left.base, left.head).map { ($0, $1) }
        pairs = found.sorted { $0.base < $1.base }.map { (base[$0.base], head[$0.head]) }
        removed = left.base.dropFirst(rest).map { base[$0] }
        added = left.head.dropFirst(rest).map { head[$0] }
    }
}
