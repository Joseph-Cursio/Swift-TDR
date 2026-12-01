/// A link from one row to another (FI-6).
public struct RowLink: Hashable, Sendable, Codable, Comparable {
    public enum Kind: String, CaseIterable, Hashable, Sendable, Codable {
        /// Ambiguous identical-body candidates: never merged (D2).
        case possibleSplit = "possible-split"
    }

    public var kind: Kind
    public var target: TestKey

    public init(kind: Kind, target: TestKey) {
        self.kind = kind
        self.target = target
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.kind.rawValue, lhs.target) < (rhs.kind.rawValue, rhs.target)
    }
}
