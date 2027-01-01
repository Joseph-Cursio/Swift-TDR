/// A broken rule table (FI-4, E34). Loading fails, and the CLI exits 2 (RP-8).
public struct RuleTableError: Error, Hashable, Sendable, CustomStringConvertible {
    public var message: String

    public init(_ message: String) {
        self.message = message
    }

    public var description: String {
        "rule table: \(message)"
    }
}
