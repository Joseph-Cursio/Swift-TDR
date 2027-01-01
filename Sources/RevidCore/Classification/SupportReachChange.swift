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
        let reached = Set(differences(base: base, head: head).map { item in
            if case .resource = item.kind { return SupportCause(kind: .resource, path: item.file) }
            return SupportCause(kind: .helper, path: item.file)
        })
        // E146: it moved to a file of its target that gives its names another module's meaning. For another target,
        // ``TargetSurroundings`` says what its names reach.
        guard base.file != head.file, base.key.module == head.key.module,
              FileImport.mayRedirect(from: base.imports, to: head.imports) else {
            return reached
        }
        return reached.union([SupportCause(kind: .imports, path: head.file)])
    }

    /// What only the head test reaches or, when there is nothing, what only the base test did; empty when both reach
    /// the same texts. The names of the base test's suites count as the head's (``SuiteCounterparts``).
    static func differences(base: InventoryEntry, head: InventoryEntry) -> [ReachedSupport] {
        guard base.reachedSupport != head.reachedSupport else {
            return []
        }
        let gained = gained(head.reachedSupport, base: base, head: head)
        guard gained.isEmpty else { return gained }
        let headTexts = Set(head.reachedSupport.map(\.text))
        let headKinds = Set(head.reachedSupport.map(\.kind))
        return base.reachedSupport.filter { item in
            !headTexts.contains(item.text) && !headTexts.contains(renamed(item, base: base, head: head))
                && (item.isCertain || headKinds.contains(item.kind))
        }
    }

    /// Those of `items`, which the head test reaches, that the base test did not.
    static func gained(
        _ items: [ReachedSupport], base: InventoryEntry, head: InventoryEntry
    ) -> [ReachedSupport] {
        let baseTexts = Set(base.reachedSupport.flatMap { [$0.text, renamed($0, base: base, head: head)] })
        let baseKinds = Set(base.reachedSupport.map(\.kind))
        return items.filter { !baseTexts.contains($0.text) && ($0.isCertain || baseKinds.contains($0.kind)) }
    }

    private static func renamed(_ item: ReachedSupport, base: InventoryEntry, head: InventoryEntry) -> String {
        SuiteCounterparts.renaming(item.text, from: base.key.suitePath.reversed(), to: head.key.suitePath.reversed())
    }
}
