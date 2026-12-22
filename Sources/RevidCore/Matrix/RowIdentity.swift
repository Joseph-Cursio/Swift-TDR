/// E119: which row of a matrix: its key, and its declarations' lines, since two rows can share a key
/// after ID-3's tie-breaker.
public struct RowIdentity: Hashable, Sendable, Codable, Comparable {
    public var key: TestKey
    public var baseSpan: LineSpan?
    public var headSpan: LineSpan?

    public init(key: TestKey, baseSpan: LineSpan? = nil, headSpan: LineSpan? = nil) {
        self.key = key
        self.baseSpan = baseSpan
        self.headSpan = headSpan
    }

    private var hasLines: Bool { baseSpan != nil || headSpan != nil }

    private var lines: [Int] {
        [headSpan, baseSpan].flatMap { [$0?.start ?? 0, $0?.end ?? 0] }
    }

    /// Whether the two can be one row: the same key, and the same lines where both give them.
    public func matches(_ other: Self) -> Bool {
        key == other.key && (self == other || !hasLines || !other.hasLines)
    }

    /// By key, then the lines at head, then at the base (NFR-1).
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.key == rhs.key ? lhs.lines.lexicographicallyPrecedes(rhs.lines) : lhs.key < rhs.key
    }
}
