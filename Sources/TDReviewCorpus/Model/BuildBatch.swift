/// One `corpus build` invocation on a draw: the load averages before its first pull request and after
/// its last (absent while it runs or when it was interrupted).
public struct BuildBatch: Codable, Hashable, Sendable {
    /// 1 for the draw's first batch.
    public var number: Int
    /// The 1, 5 and 15 minute load averages before the batch.
    public var loadBefore: [Double]
    /// The load averages after the batch.
    public var loadAfter: [Double]?

    /// A batch of the given values.
    public init(number: Int, loadBefore: [Double], loadAfter: [Double]? = nil) {
        self.number = number
        self.loadBefore = loadBefore
        self.loadAfter = loadAfter
    }
}
