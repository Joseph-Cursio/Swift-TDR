/// A link from one row to another (FI-6).
public struct RowLink: Hashable, Sendable, Codable, Comparable {
    public enum Kind: String, CaseIterable, Hashable, Sendable, Codable {
        /// Ambiguous identical-body candidates: never merged (D2).
        case possibleSplit = "possible-split"
    }

    public var kind: Kind
    public var target: TestKey
    /// E119: the lines of the target's declarations at the other revision, since `target` can name more tests than
    /// those linked. Empty when not known. Set by classification and never encoded.
    public var targetSpans: Set<LineSpan> = []

    private enum CodingKeys: String, CodingKey {
        case kind, target
    }

    public init(kind: Kind, target: TestKey, targetSpans: Set<LineSpan> = []) {
        self.kind = kind
        self.target = target
        self.targetSpans = targetSpans
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.kind.rawValue, lhs.target) < (rhs.kind.rawValue, rhs.target)
    }
}
