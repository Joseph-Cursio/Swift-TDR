/// E148: the range that a literal is a bound of.
public struct LiteralRange: Hashable, Sendable {
    public var bounds: ClosedRange<Int>
    /// A loop goes through its values.
    public var isTried: Bool

    public init(bounds: ClosedRange<Int>, isTried: Bool) {
        self.bounds = bounds
        self.isTried = isTried
    }

    public func contains(_ other: ClosedRange<Int>) -> Bool {
        bounds.contains(other.lowerBound) && bounds.contains(other.upperBound)
    }
}
