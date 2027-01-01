/// Pairs base tests with head tests before any class is assigned (ID-3, ID-5, ID-6, D1, D2, D6).
///
/// Tie-breakers are first decided over base ∪ head (``CrossRevisionCollisions``, ID-3). Then
/// three passes, in order (D6 matching order):
/// 1. Same key (`method: key`). A key that still collides (same key, same file) pairs by key
///    only when it has exactly one entry on each side; otherwise only entries with an
///    identical body and `arguments:` pair, one to one, and the rest go on (ID-3, D2).
/// 2. Identical non-empty bodies among discovered tests, one to one, same framework
///    (`method: identical-body`). An ambiguous body hash matches nothing; its tests carry
///    `possible-split` links (ID-5, D2).
/// 3. A base test still unmatched whose function is still in head but no longer
///    discoverable becomes Silenced (D6, ``NoLongerDiscoverableMatcher``).
///
/// Every input is sorted first, so the outcome does not depend on input order (NFR-1).
struct TestMatcher {
    /// A base test and the head test it was matched to.
    struct Pair {
        var base: InventoryEntry
        var head: InventoryEntry
        var match: TestMatch
        /// E106: the entries are read without a fold one of them had (``ChangeClassifier``).
        var isUnfolded = false
        /// E147: the base has another test of this name that isn't plainly off, as in the other branch of an `#if`:
        /// which of the two ran isn't known.
        var hasOtherLiveBase = false
        /// E147: so has the head, where this one is plainly off.
        var hasOtherLiveHead = false
    }

    /// A test left unmatched on one side, with links to the tests it might have become
    /// or come from (D2).
    struct Unmatched {
        var entry: InventoryEntry
        var links: [RowLink]
    }

    /// A base test that the runner no longer finds.
    struct Undiscovered {
        var entry: InventoryEntry
        /// The head function that has the test's body unchanged, if one does (E142).
        var function: TestKey?
    }

    /// The body identity used for rename/move matching (ID-5, D2): same framework,
    /// same body hash. The module may differ.
    private struct BodyIdentity: Hashable {
        var framework: String
        var bodyHash: String
    }

    /// Base entries after cross-revision tie-breaking (ID-3).
    let resolvedBase: [InventoryEntry]
    /// Head entries after cross-revision tie-breaking (ID-3).
    let resolvedHead: [InventoryEntry]
    /// Pairs found by key or by identical body.
    private(set) var pairs: [Pair] = []
    /// Base tests whose function is still in head but no longer discoverable (D6).
    private(set) var noLongerDiscoverable: [Undiscovered] = []
    /// Base tests nothing matched.
    private(set) var dropped: [Unmatched] = []
    /// Head tests nothing matched.
    private(set) var added: [Unmatched] = []

    init(base: InventorySnapshot, head: InventorySnapshot) {
        let resolved = CrossRevisionCollisions.resolve(base: base.entries, head: head.entries)
        resolvedBase = resolved.base
        resolvedHead = resolved.head
        var unmatchedBase = resolved.base.sorted(by: Self.precedes)
        var unmatchedHead = resolved.head.sorted(by: Self.precedes)
        let ambiguousKeys = pairByKey(base: &unmatchedBase, head: &unmatchedHead)
        var leftovers = matchIdenticalBodies(base: unmatchedBase, head: unmatchedHead)
        let silenced = NoLongerDiscoverableMatcher.silenced(
            of: leftovers.base.map(\.entry),
            baseUndiscovered: base.undiscovered + base.unbuilt,
            headUndiscovered: head.undiscovered + head.unbuilt
        )
        noLongerDiscoverable = leftovers.base.indices.compactMap { index in
            silenced[index].map { Undiscovered(entry: leftovers.base[index].entry, function: $0) }
        }
        leftovers.base = leftovers.base.indices.filter { silenced[$0] == nil }.map { leftovers.base[$0] }
        Self.linkCollisionLeftovers(ambiguousKeys, base: &leftovers.base, head: &leftovers.head)
        let liveBase = Set(resolvedBase.filter { !$0.isSwitchedOff }.map(\.key))
        let liveHead = Set(resolvedHead.filter { !$0.isSwitchedOff }.map(\.key))
        for index in pairs.indices {
            let (old, new) = (pairs[index].base, pairs[index].head)
            pairs[index].hasOtherLiveBase = old.isSwitchedOff && liveBase.contains(old.key)
            pairs[index].hasOtherLiveHead = new.isSwitchedOff && liveHead.contains(new.key)
        }
        pairs.sort { lhs, rhs in
            if Self.precedes(lhs.base, rhs.base) { return true }
            return !Self.precedes(rhs.base, lhs.base) && Self.precedes(lhs.head, rhs.head)
        }
        dropped = leftovers.base
        added = leftovers.head
    }

    /// A total order on entries: key, then file, then position, then body and the remaining
    /// facts, so entries that share a key and file never depend on input order (NFR-1).
    static func precedes(_ lhs: InventoryEntry, _ rhs: InventoryEntry) -> Bool {
        if lhs.key != rhs.key { return keyPrecedes(lhs.key, rhs.key) }
        if lhs.file != rhs.file { return lhs.file < rhs.file }
        if lhs.span.start != rhs.span.start { return lhs.span.start < rhs.span.start }
        if lhs.span.end != rhs.span.end { return lhs.span.end < rhs.span.end }
        return orderFields(lhs).lexicographicallyPrecedes(orderFields(rhs))
    }

    /// The remaining facts that order two entries sharing key, file and span (NFR-1).
    private static func orderFields(_ entry: InventoryEntry) -> [String] {
        let separator = "\u{1F}"
        return [
            entry.bodyHash,
            entry.framework,
            entry.arguments?.text ?? "",
            entry.traits.joined(separator: separator),
            entry.silenceMarkers.joined(separator: separator),
            entry.isEmptyBody ? "empty" : "body",
            entry.flags.map(\.rawValue).sorted().joined(separator: separator),
        ]
    }

    /// Orders keys by their display form, falling back to the module for the rare
    /// keys whose display forms coincide (`A.B/x` from module `A.B` or suite `B`).
    static func keyPrecedes(_ lhs: TestKey, _ rhs: TestKey) -> Bool {
        if lhs.description != rhs.description { return lhs.description < rhs.description }
        return lhs.module < rhs.module
    }

    /// ID-6, D1: same key is a match with score 1.0. ID-3, D2: a key that still collides
    /// pairs by key only with exactly one entry per side; a larger group pairs one to one on
    /// identical (body hash, `arguments:` text) and leaves the rest for the later passes.
    /// Never fabricates a pair. Returns the keys of those larger groups.
    private mutating func pairByKey(base: inout [InventoryEntry], head: inout [InventoryEntry]) -> Set<TestKey> {
        let baseGroups = Dictionary(grouping: base, by: \.key)
        let headGroups = Dictionary(grouping: head, by: \.key)
        var remainingBase: [InventoryEntry] = []
        var remainingHead: [InventoryEntry] = []
        var ambiguous = Set<TestKey>()
        for key in Set(baseGroups.keys).union(headGroups.keys) {
            let baseGroup = baseGroups[key] ?? []
            let headGroup = headGroups[key] ?? []
            if baseGroup.count == 1, headGroup.count == 1 {
                pairs.append(Pair(base: baseGroup[0], head: headGroup[0], match: Self.keyMatch))
                continue
            }
            guard !baseGroup.isEmpty, !headGroup.isEmpty else {
                remainingBase += baseGroup
                remainingHead += headGroup
                continue
            }
            ambiguous.insert(key)
            var unusedHead = headGroup
            var unusedBase = baseGroup
            // Overloads with one body are told apart by their parameters (E149).
            for hasSameParameters in [true, false] {
                unusedBase = unusedBase.filter { entry in
                    let partner = unusedHead.firstIndex { candidate in
                        candidate.bodyHash == entry.bodyHash && candidate.arguments?.text == entry.arguments?.text
                            && (!hasSameParameters || candidate.arguments?.declared == entry.arguments?.declared)
                    }
                    guard let partner else { return true }
                    pairs.append(Pair(base: entry, head: unusedHead.remove(at: partner), match: Self.keyMatch))
                    return false
                }
            }
            remainingBase += unusedBase
            remainingHead += unusedHead
        }
        base = remainingBase.sorted(by: Self.precedes)
        head = remainingHead.sorted(by: Self.precedes)
        return ambiguous
    }

    /// ID-5, D2: a body hash shared by exactly one unmatched base test and one unmatched
    /// head test of the same framework is a rename or move. A hash shared by more than one
    /// on either side matches nothing, and each test links to every test on the other side
    /// of its group. Empty bodies never match. Returns what is left on each side.
    private mutating func matchIdenticalBodies(
        base: [InventoryEntry],
        head: [InventoryEntry]
    ) -> (base: [Unmatched], head: [Unmatched]) {
        let baseGroups = Self.groupByBody(base)
        let headGroups = Self.groupByBody(head)
        var baseLinks = [[RowLink]](repeating: [], count: base.count)
        var headLinks = [[RowLink]](repeating: [], count: head.count)
        var pairedBase = Set<Int>()
        var pairedHead = Set<Int>()
        for (identity, baseIndices) in baseGroups {
            guard let headIndices = headGroups[identity] else { continue }
            if baseIndices.count == 1, headIndices.count == 1 {
                pairs.append(Pair(base: base[baseIndices[0]], head: head[headIndices[0]], match: Self.bodyMatch))
                pairedBase.insert(baseIndices[0])
                pairedHead.insert(headIndices[0])
                continue
            }
            let toHead = Self.splitLinks(to: headIndices.map { head[$0] })
            let toBase = Self.splitLinks(to: baseIndices.map { base[$0] })
            for index in baseIndices { baseLinks[index] = toHead }
            for index in headIndices { headLinks[index] = toBase }
        }
        let leftBase = base.indices
            .filter { !pairedBase.contains($0) }
            .map { Unmatched(entry: base[$0], links: baseLinks[$0]) }
        let leftHead = head.indices
            .filter { !pairedHead.contains($0) }
            .map { Unmatched(entry: head[$0], links: headLinks[$0]) }
        return (leftBase, leftHead)
    }

    /// ID-3, D2: tests of a still-colliding key group left unmatched on both sides end
    /// Dropped / New, linked across the group with `possible-split` (the target key is the
    /// group's shared key), so the reader sees that they may be the same test.
    private static func linkCollisionLeftovers(
        _ ambiguousKeys: Set<TestKey>,
        base: inout [Unmatched],
        head: inout [Unmatched]
    ) {
        guard !ambiguousKeys.isEmpty else { return }
        let baseKeys = Set(base.map(\.entry.key)).intersection(ambiguousKeys)
        let headKeys = Set(head.map(\.entry.key)).intersection(ambiguousKeys)
        let linked = baseKeys.intersection(headKeys)
        // The whole group on the other side, which holds any identical body already linked there.
        func addLinks(to side: inout [Unmatched], from other: [InventoryEntry]) {
            for index in side.indices where linked.contains(side[index].entry.key) {
                let key = side[index].entry.key
                let group = splitLinks(to: other.filter { $0.key == key })
                side[index].links = (side[index].links.filter { $0.target != key } + group).sorted()
            }
        }
        let (baseEntries, headEntries) = (base.map(\.entry), head.map(\.entry))
        addLinks(to: &base, from: headEntries)
        addLinks(to: &head, from: baseEntries)
    }

    private static func groupByBody(_ entries: [InventoryEntry]) -> [BodyIdentity: [Int]] {
        var groups: [BodyIdentity: [Int]] = [:]
        for (index, entry) in entries.enumerated() where !entry.isEmptyBody {
            groups[BodyIdentity(framework: entry.framework, bodyHash: entry.bodyHash), default: []].append(index)
        }
        return groups
    }

    /// D2, D14: sorted `possible-split` links, one per distinct target.
    private static func splitLinks(to targets: [InventoryEntry]) -> [RowLink] {
        Dictionary(grouping: targets, by: \.key).map { key, entries in
            RowLink(kind: .possibleSplit, target: key, targetSpans: Set(entries.map(\.span)))
        }
        .sorted()
    }

    /// D1: a same-key pair.
    private static let keyMatch = TestMatch(method: .key, score: 1.0, threshold: 1.0)
    /// D1: a rename or move with an identical body.
    private static let bodyMatch = TestMatch(method: .identicalBody, score: 1.0, threshold: 1.0)
}
