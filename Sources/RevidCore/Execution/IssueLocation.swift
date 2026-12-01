/// A place in the tested package: a path relative to the package root where the profile can
/// make one, else the runner's own spelling (11.3, invariant 2).
public struct IssueLocation: Hashable, Sendable, Codable, Comparable {
    public var path: String
    public var line: Int
    /// `nil` when the channel reports lines only (XCTest's console).
    public var column: Int?

    public init(path: String, line: Int, column: Int? = nil) {
        self.path = path
        self.line = line
        self.column = column
    }

    /// `path:line:column`, or `path:line` without a column.
    public var description: String {
        column.map { "\(path):\(line):\($0)" } ?? "\(path):\(line)"
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.path != rhs.path { return lhs.path < rhs.path }
        if lhs.line != rhs.line { return lhs.line < rhs.line }
        return (lhs.column ?? 0) < (rhs.column ?? 0)
    }
}
