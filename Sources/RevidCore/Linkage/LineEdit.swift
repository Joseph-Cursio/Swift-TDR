/// One step of a line diff (CL-7, E44): a line kept, deleted from the old text or inserted from
/// the new one.
public struct LineEdit: Hashable, Sendable {
    /// What the step does.
    public enum Kind: String, Hashable, Sendable {
        case equal
        case delete
        case insert
    }

    /// What the step does.
    public var kind: Kind
    /// 1-based. The old line kept or deleted; for an insertion, the old line it comes before
    /// (one past the last line at the end of the text).
    public var oldLine: Int
    /// 1-based. The new line kept or inserted; for a deletion, the new line it comes before
    /// (one past the last line at the end of the text).
    public var newLine: Int

    /// An edit from its parts.
    public init(kind: Kind, oldLine: Int, newLine: Int) {
        self.kind = kind
        self.oldLine = oldLine
        self.newLine = newLine
    }
}
