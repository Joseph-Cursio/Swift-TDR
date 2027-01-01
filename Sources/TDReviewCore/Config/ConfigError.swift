/// CF-1: a configuration file TD-Review cannot use (RP-8: exit 2). It names the file and, when the
/// parser knows it, the line.
public struct ConfigError: Error, Hashable, Sendable, CustomStringConvertible {
    /// Where the file came from, as the header names it (`.td-review.yml at base 3f1c2ab`).
    public var origin: String
    /// 1-based line, when known.
    public var line: Int?
    public var message: String

    public init(origin: String, message: String, line: Int? = nil) {
        self.origin = origin
        self.line = line
        self.message = message
    }

    public var description: String {
        let place = line.map { "\(origin), line \($0)" } ?? origin
        return "\(place): \(message)"
    }
}
