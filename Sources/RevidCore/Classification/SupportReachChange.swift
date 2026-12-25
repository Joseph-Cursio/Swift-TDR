/// D9, CL-2 (#42): whether a test that didn't change reaches other support declarations than it did: it moved to a
/// suite, file or target where a name it uses is declared differently, or the declaration it used moved away or was
/// renamed. ``SupportAnalysis`` compares each declaration with itself, so it sees no change there.
enum SupportReachChange {
    /// Cause `helper` for the file of each of the ``differences(base:head:)``. A test whose own text or traits changed
    /// has no cause here: what it reaches changed with it. Nor has one whose arguments did, unless it `isUnfolded`:
    /// no other part of its row then speaks for the helper whose fold was set aside (E106).
    static func causes(
        base: InventoryEntry, head: InventoryEntry, isUnfolded: Bool = false
    ) -> Set<SupportCause> {
        guard base.bodyHash == head.bodyHash, base.foldedBodyHash == head.foldedBodyHash,
              isUnfolded || base.arguments?.text == head.arguments?.text, base.traits.sorted() == head.traits.sorted()
        else { return [] }
        return Set(differences(base: base, head: head).map { SupportCause(kind: .helper, path: $0.file) })
    }

    /// The declarations that only the head test reaches or, when there are none, that only the base test did; empty
    /// when both reach the same texts. The names of the base test's suites count as the head's
    /// (``SuiteCounterparts``).
    static func differences(base: InventoryEntry, head: InventoryEntry) -> [ReachedSupport] {
        guard base.reachedSupport != head.reachedSupport else {
            return []
        }
        let (from, to) = (Array(base.key.suitePath.reversed()), Array(head.key.suitePath.reversed()))
        func renamed(_ item: ReachedSupport) -> String {
            SuiteCounterparts.renaming(item.text, from: from, to: to)
        }
        let headTexts = Set(head.reachedSupport.map(\.text))
        let baseTexts = Set(base.reachedSupport.flatMap { [$0.text, renamed($0)] })
        let gained = head.reachedSupport.filter { !baseTexts.contains($0.text) }
        let lost = base.reachedSupport.filter { !headTexts.contains($0.text) && !headTexts.contains(renamed($0)) }
        return gained.isEmpty ? lost : gained
    }
}
