import TDReviewCore
import Testing

private typealias Fixture = ClassificationFixture

/// SplitMix64: a seeded generator, so every run draws the same inventories (NFR-1).
private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// Random base / head inventories drawn from small pools, so keys collide, bodies repeat,
/// and undiscovered functions relate to removed tests.
private struct RandomInventories {
    private static let names = ["a()", "b()", "testC", "c", "ab()", "f(x:)"]
    private static let files = ["Tests/LedgerTests/A.swift", "Tests/LedgerTests/B.swift"]
    private static let modules = ["LedgerTests", "MoneyTests"]
    private static let bodies = ["x", "y", "z", "w", "v"]
    private static let markers = ["disabled", "with-known-issue"]

    var generator: SeededGenerator

    mutating func snapshots() -> (base: InventorySnapshot, head: InventorySnapshot) {
        let base = (0..<Int.random(in: 0...8, using: &generator)).map { _ in entry() }
        var head: [InventoryEntry] = []
        for entry in base where Bool.random(using: &generator) {
            head.append(mutated(entry))
        }
        head += (0..<Int.random(in: 0...4, using: &generator)).map { _ in entry() }
        return (
            InventorySnapshot(entries: IdentityResolver.resolveCollisions(base), undiscovered: undiscovered()),
            InventorySnapshot(entries: IdentityResolver.resolveCollisions(head), undiscovered: undiscovered())
        )
    }

    mutating func shuffled(_ snapshot: InventorySnapshot) -> InventorySnapshot {
        InventorySnapshot(
            entries: snapshot.entries.shuffled(using: &generator),
            undiscovered: snapshot.undiscovered.shuffled(using: &generator)
        )
    }

    private mutating func pick(_ pool: [String]) -> String {
        pool[Int.random(in: 0..<pool.count, using: &generator)]
    }

    private mutating func entry() -> InventoryEntry {
        let body = pick(Self.bodies)
        return Fixture.entry(
            pick(Self.names),
            module: pick(Self.modules),
            file: pick(Self.files),
            line: Int.random(in: 1...3, using: &generator),
            body: body,
            isEmptyBody: body == "v",
            markers: Bool.random(using: &generator) ? [] : [pick(Self.markers)],
            arguments: Bool.random(using: &generator) ? nil : Fixture.arrayArguments([pick(Self.bodies)])
        )
    }

    private mutating func mutated(_ entry: InventoryEntry) -> InventoryEntry {
        var copy = entry
        copy.key.tieBreakerFile = nil
        copy.flags.remove(.locationDependent)
        switch Int.random(in: 0...3, using: &generator) {
        case 0: copy.bodyHash = pick(Self.bodies)
        case 1: copy.key.name = pick(Self.names)
        case 2: copy.silenceMarkers.append(pick(Self.markers))
        default: break
        }
        return copy
    }

    private mutating func undiscovered() -> [UndiscoveredFunction] {
        (0..<Int.random(in: 0...3, using: &generator)).map { _ in
            Fixture.undiscovered(pick(Self.names), module: pick(Self.modules), body: pick(Self.bodies))
        }
    }
}

@Suite("Matching invariants over random inventories (CL-1, ID-3, ID-5, D2, D6, NFR-1)")
struct MatchingInvariantTests {
    private static func bare(_ key: TestKey?) -> TestKey? {
        guard var key else { return nil }
        key.tieBreakerFile = nil
        return key
    }

    private static func counts(_ keys: [TestKey?]) -> [TestKey: Int] {
        keys.compactMap(\.self).reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }

    @Test("Every base and head entry lands in exactly one row; rows equal distinct identities; order-free")
    func randomInventories() {
        var inventories = RandomInventories(generator: SeededGenerator(state: 0x5EED))
        for _ in 0..<300 {
            let (base, head) = inventories.snapshots()
            let result = Fixture.classify(base: base, head: head)

            #expect(Self.counts(result.rows.map { Self.bare($0.baseKey) })
                == Self.counts(base.entries.map { Self.bare($0.key) }))
            #expect(Self.counts(result.rows.map { Self.bare($0.headKey) })
                == Self.counts(head.entries.map { Self.bare($0.key) }))
            let matched = result.rows.count { $0.baseKey != nil && $0.headKey != nil }
            #expect(result.rows.count == base.entries.count + head.entries.count - matched)
            #expect(result.classCounts.map(\.1).reduce(0, +) == result.rows.count)
            for row in result.rows {
                #expect(row.baseKey != nil || row.headKey != nil)
                #expect((row.match != nil) == (row.baseKey != nil && row.headKey != nil))
                #expect(row.key == (row.headKey ?? row.baseKey))
            }

            let reshuffled = Fixture.classify(base: inventories.shuffled(base), head: inventories.shuffled(head))
            #expect(reshuffled == result)
        }
    }
}
