import TDReviewCore
import Testing

@Suite("Verdict levels (§6.7)")
struct VerdictLevelTests {
    @Test("The level list is closed and in display order (FI-4)")
    func closedList() {
        #expect(VerdictLevel.allCases.map(\.rawValue) == [
            "most-suspicious", "suspicious", "verify", "note",
            "indeterminate", "uninformative", "expected", "neutral",
        ])
    }

    @Test("The primary finding is the highest level: the minimum in display order (FI-1)")
    func primaryIsMinimum() {
        let levels: [VerdictLevel] = [.expected, .note, .suspicious, .neutral]
        #expect(levels.min() == .suspicious)
    }

    @Test("pending is not a PR-level verdict")
    func noPending() {
        #expect(VerdictLevel(rawValue: "pending") == nil)
    }

    @Test("Every level but neutral flags a row")
    func flagged() {
        #expect(VerdictLevel.allCases.filter(\.isFlagged).count == VerdictLevel.allCases.count - 1)
        #expect(!VerdictLevel.neutral.isFlagged)
    }
}
