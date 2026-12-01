/// One doc-lint finding, printed as `path:line: message`.
public struct DocLintViolation: Hashable, Comparable, CustomStringConvertible, Sendable {
    /// Path relative to the linted root.
    public let path: String
    /// 1-based line number.
    public let line: Int
    /// What is wrong, naming the ID (`unknown requirement EX-14`).
    public let message: String

    /// The `path:line: message` form.
    public var description: String { "\(path):\(line): \(message)" }

    /// Creates a violation at `path`:`line`.
    public init(path: String, line: Int, message: String) {
        self.path = path
        self.line = line
        self.message = message
    }

    /// Path, then line, then message: the order the linter prints in (NFR-1).
    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.path != rhs.path { return lhs.path < rhs.path }
        if lhs.line != rhs.line { return lhs.line < rhs.line }
        return lhs.message < rhs.message
    }
}
