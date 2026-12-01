/// One link from a test row to a production hunk (WL-1, E45).
public struct HunkLink: Hashable, Sendable, Codable, Comparable {
    public var hunk: HunkID
    public var via: LinkMethod
    /// The sides whose test version made the link, sorted (base before head).
    public var sides: [Revision]
    /// The changed symbols' names that matched, sorted.
    public var symbols: [String]

    public init(hunk: HunkID, via: LinkMethod, sides: [Revision], symbols: [String]) {
        self.hunk = hunk
        self.via = via
        self.sides = sides.sorted { $0 == .base && $1 == .head }
        self.symbols = Array(Set(symbols)).sorted()
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.hunk, lhs.via.rawValue) < (rhs.hunk, rhs.via.rawValue)
    }
}
