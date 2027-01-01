/// TQ-1, TQ-4, TQ-5: counts over new and modified tests, with their denominator. Never a
/// score: integers and rule lists only, and no field combines them.
public struct TestQualityBlock: Hashable, Sendable, Codable {
    /// New, modified and expectation-rerecorded rows.
    public var population: Int
    /// All seven buckets in TQ-1's order; they sum to ``population``.
    public var buckets: [TestQualityBucketCount]
    public var removed: RemovedGuarantees
    /// TQ-4: no sensitivity provider ran.
    public var mutation: String

    public init(population: Int, buckets: [TestQualityBucketCount], removed: RemovedGuarantees) {
        self.population = population
        self.buckets = buckets
        self.removed = removed
        mutation = Self.mutationNotRun
    }

    /// TQ-4's P0 disclosure.
    public static let mutationNotRun = "mutation: not run (test strength on changed lines unknown)"

    /// The count of `bucket`.
    public func count(_ bucket: TestQualityBucket) -> Int {
        buckets.first { $0.bucket == bucket }?.count ?? 0
    }
}
