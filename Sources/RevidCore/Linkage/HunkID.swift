/// A production hunk's identity (CL-7, E44): `path:start-end` over its changed lines in the
/// post-image, or in the pre-image for a pure deletion.
public struct HunkID: Hashable, Sendable, Codable, Comparable, CustomStringConvertible {
    public var path: String
    public var start: Int
    public var end: Int
    /// A pure deletion, numbered by its pre-image: never the same hunk as a post-image span with
    /// the same numbers.
    public var removed: Bool

    public init(path: String, start: Int, end: Int, removed: Bool = false) {
        self.path = path
        self.start = start
        self.end = end
        self.removed = removed
    }

    /// `Sources/Ledger/Money.swift:41-58`; a pure deletion reads `… (removed)`.
    public var description: String {
        "\(path):\(lines)"
    }

    /// `41-58`, or `30-31 (removed)` for a pure deletion.
    public var lines: String {
        "\(start)-\(end)" + (removed ? " (removed)" : "")
    }

    /// By path, then start, then end, then post-image before pre-image (NFR-1).
    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.path, lhs.start, lhs.end, lhs.removed ? 1 : 0) < (rhs.path, rhs.start, rhs.end, rhs.removed ? 1 : 0)
    }
}
