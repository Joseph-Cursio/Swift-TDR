/// What checking one file found.
public struct FileCheck: Sendable {
    /// Unresolved references and malformed ranges, sorted.
    public var violations: [DocLintViolation]
    /// How many IDs were checked, ranges and lists expanded.
    public var referenceCount: Int
    /// The allowlist entries that covered a reference.
    public var usedEntries: Set<AllowlistEntry>
}
