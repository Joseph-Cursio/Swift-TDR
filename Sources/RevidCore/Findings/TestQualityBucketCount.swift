/// One TQ-1 bucket: its count and the rules (or reasons) behind it, in TQ-1's list order.
public struct TestQualityBucketCount: Hashable, Sendable, Codable {
    public var bucket: TestQualityBucket
    public var count: Int
    /// The rules present, in TQ-1's list order; for unbucketed rows, `gated`, `H1`, `B1` or `Z1`.
    public var rules: [String]
    /// Randomised rows in this bucket (pass on both: "no counterexample in n trials").
    public var randomised: Int
    /// The distinct trial budgets of those rows (TQ-1, SW-16b).
    public var trialBudgets: [Int?]

    public init(
        bucket: TestQualityBucket, count: Int, rules: [String], randomised: Int = 0, trialBudgets: [Int?] = []
    ) {
        self.bucket = bucket
        self.count = count
        self.rules = rules
        self.randomised = randomised
        self.trialBudgets = trialBudgets
    }

    /// No row fell in this bucket (TQ-1 lists only non-empty buckets).
    public var isEmpty: Bool {
        count == .zero
    }
}
