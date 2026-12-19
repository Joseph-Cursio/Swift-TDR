/// E119: which row of a matrix: its key, and its declarations' lines, since two rows can share a key
/// after ID-3's tie-breaker.
public struct RowIdentity: Hashable, Sendable {
    public var key: TestKey
    public var baseSpan: LineSpan?
    public var headSpan: LineSpan?

    public init(key: TestKey, baseSpan: LineSpan? = nil, headSpan: LineSpan? = nil) {
        self.key = key
        self.baseSpan = baseSpan
        self.headSpan = headSpan
    }
}
