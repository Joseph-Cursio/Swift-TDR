/// One test as a revision's tree declares it, for joining a run's results to its row (E18, E119).
///
/// Two declarations can share a key even after ID-3's tie-breaker: the branches of an `#if`, or
/// overloads in one file. The counts and the span tell whose result a result is, or that it cannot be told.
public struct TestDeclaration: Hashable, Sendable, Codable {
    public var key: TestKey
    /// The declaration's lines in ``TestKey/tieBreakerFile``'s file; `nil` when not known.
    public var span: LineSpan?
    /// The tree's declarations with this module, suite path and name, in any file, this one included.
    public var namesakes: Int
    /// Those of them with this very key, tie-breaker included.
    public var twins: Int

    public init(key: TestKey, span: LineSpan? = nil, namesakes: Int = 1, twins: Int = 1) {
        self.key = key
        self.span = span
        self.namesakes = namesakes
        self.twins = twins
    }
}
