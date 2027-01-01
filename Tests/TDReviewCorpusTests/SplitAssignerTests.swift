@testable import TDReviewCorpus
import Testing

@Suite("§13.3: the split by repository is seeded and deterministic")
struct SplitAssignerTests {
    @Test("The same seed and repository always give the same split")
    func deterministic() throws {
        let first = try SplitAssigner(seed: "PackageList@x", tuningPermille: 300, contamination: [])
        let second = try SplitAssigner(seed: "PackageList@x", tuningPermille: 300, contamination: [])
        for databaseId in 1...500 {
            #expect(first.assign(databaseId: databaseId, names: []) == second.assign(databaseId: databaseId, names: []))
        }
    }

    @Test("About the requested share of repositories is tuning")
    func fraction() throws {
        let assigner = try SplitAssigner(seed: "PackageList@x", tuningPermille: 300, contamination: [])
        let tuning = (1...10_000).count { assigner.assign(databaseId: $0, names: []).split == .tuning }
        #expect((2_850...3_150).contains(tuning))
    }

    @Test("A different seed gives a different split")
    func seedMatters() throws {
        let first = try SplitAssigner(seed: "seed-1", tuningPermille: 500, contamination: [])
        let second = try SplitAssigner(seed: "seed-2", tuningPermille: 500, contamination: [])
        let differing = (1...200).count {
            first.assign(databaseId: $0, names: []).split != second.assign(databaseId: $0, names: []).split
        }
        #expect(differing > 50)
    }

    @Test("The threshold is the per-mille share of 2^64; 0 is never tuning and 1000 always")
    func threshold() throws {
        #expect(SplitAssigner.threshold(permille: 0) == 0)
        #expect(SplitAssigner.threshold(permille: 500) == UInt64(1) << 63)
        #expect(SplitAssigner.threshold(permille: 1_000) == nil)
        let none = try SplitAssigner(seed: "s", tuningPermille: 0, contamination: [])
        let all = try SplitAssigner(seed: "s", tuningPermille: 1_000, contamination: [])
        #expect((1...300).allSatisfy { none.assign(databaseId: $0, names: []).split == .evaluation })
        #expect((1...300).allSatisfy { all.assign(databaseId: $0, names: []).split == .tuning })
    }

    @Test("The hash reads the first 8 bytes of SHA256(seed|split|id) as a big-endian number")
    func hashPrefix() {
        let hash = RankHash.split(seed: "s", databaseId: 42)
        let value = UInt64(hash.prefix(16), radix: 16) ?? 0
        let expected = value < (SplitAssigner.threshold(permille: 300) ?? 0)
        #expect(SplitAssigner.hashSaysTuning(seed: "s", databaseId: 42, tuningPermille: 300) == expected)
        #expect(hash.count == 64)
    }

    @Test("A share outside 0...1000 is refused")
    func badShare() {
        #expect(throws: CorpusError.self) {
            try SplitAssigner(seed: "s", tuningPermille: 1_001, contamination: [])
        }
    }

    @Test("Contamination repositories are tuning whatever their hash, matched case-insensitively")
    func contamination() throws {
        let assigner = try SplitAssigner(seed: "s", tuningPermille: 0, contamination: ["Apple/Swift-Algorithms"])
        let forced = assigner.assign(databaseId: 7, names: ["apple/swift-algorithms"])
        #expect(forced == SplitAssignment(split: .tuning, reason: .contamination))
        let renamed = assigner.assign(databaseId: 7, names: ["apple/swift-algos", "APPLE/swift-algorithms"])
        #expect(renamed.reason == .contamination)
        #expect(assigner.assign(databaseId: 7, names: ["apple/swift-numerics"]) == SplitAssignment(
            split: .evaluation, reason: .hash
        ))
    }
}
