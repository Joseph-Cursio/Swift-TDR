/// One ID a file refers to, after ranges and lists are expanded.
public struct Reference: Hashable, Sendable {
    /// What the ID names.
    public let kind: ReferenceKind
    /// The ID as it is defined: `EX-8`, `E62`, `§12.6`.
    public let id: String
    /// The text it was read from, when that is a range or list (`EX-1–6`); else the ID itself.
    public let written: String
    /// UTF-16 offset of the written text in the file.
    public let offset: Int

    /// Creates a reference.
    public init(kind: ReferenceKind, id: String, written: String, offset: Int) {
        self.kind = kind
        self.id = id
        self.written = written
        self.offset = offset
    }
}
