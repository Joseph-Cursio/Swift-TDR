/// An inclusive, 1-based line range.
public struct LineSpan: Hashable, Sendable, Codable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        precondition(start <= end, "LineSpan start \(start) is after end \(end)")
        self.start = start
        self.end = end
    }
}
