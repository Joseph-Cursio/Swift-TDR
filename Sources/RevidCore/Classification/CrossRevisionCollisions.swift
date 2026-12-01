/// Decides ID-3 tie-breakers over base ∪ head before any matching (ID-2, ID-3, CL-1).
///
/// The profile resolves collisions per revision, so adding or removing a same-named test in
/// another file would change the key of a test whose own file never changed: its key match
/// breaks and it reads Dropped + New, or a rename. Here a bare key (no tie-breaker) that
/// collides in *either* snapshot gets the file tie-breaker and the `location-dependent` flag
/// on its entries in *both* snapshots, so both revisions spell the test's identity the same way.
enum CrossRevisionCollisions {
    /// ID-3: strips every tie-breaker, then tie-breaks every bare key that has more than one
    /// entry in base or in head, on both sides. Entries that lose a tie-breaker and no longer
    /// collide anywhere also lose `location-dependent`. Order of each side is kept.
    static func resolve(
        base: [InventoryEntry],
        head: [InventoryEntry]
    ) -> (base: [InventoryEntry], head: [InventoryEntry]) {
        let bareBase = base.map(stripped)
        let bareHead = head.map(stripped)
        let colliding = collidingKeys(in: bareBase).union(collidingKeys(in: bareHead))
        func tieBroken(_ entry: InventoryEntry) -> InventoryEntry {
            guard colliding.contains(entry.key) else { return entry }
            var resolved = entry
            resolved.key.tieBreakerFile = entry.file
            resolved.flags.insert(.locationDependent)
            return resolved
        }
        return (bareBase.map(tieBroken), bareHead.map(tieBroken))
    }

    /// The entry with no tie-breaker; one that had a tie-breaker drops `location-dependent`
    /// too, so ``resolve(base:head:)`` decides it afresh.
    private static func stripped(_ entry: InventoryEntry) -> InventoryEntry {
        guard entry.key.tieBreakerFile != nil else { return entry }
        var bare = entry
        bare.key.tieBreakerFile = nil
        bare.flags.remove(.locationDependent)
        return bare
    }

    /// ID-3: bare keys shared by more than one entry of one snapshot.
    private static func collidingKeys(in entries: [InventoryEntry]) -> Set<TestKey> {
        var counts: [TestKey: Int] = [:]
        for entry in entries {
            counts[entry.key, default: 0] += 1
        }
        return Set(counts.filter { $0.value > 1 }.keys)
    }
}
