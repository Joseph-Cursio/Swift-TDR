/// One reference that may stay unresolved: an ID in one file, under one heading, with a reason.
public struct AllowlistEntry: Hashable, Sendable {
    /// Path relative to the linted root.
    public let file: String
    /// The ID as a reference spells it (`SW-13`, `E62`, `§12.6`).
    public let id: String
    /// The nearest `#` / `##` heading above the reference must start with this; `nil` allows
    /// the ID anywhere in the file (Swift files have no headings).
    public let heading: String?
    /// Why the reference stays.
    public let reason: String
    /// Where the entry is declared (`#fileID`), so an unused entry can be reported there.
    public let declaredIn: String
    /// The line it is declared on.
    public let declaredAt: Int

    /// Creates an entry; `declaredIn` and `declaredAt` default to the call site.
    public init(
        file: String,
        id: String,
        heading: String?,
        reason: String,
        declaredIn: String = #fileID,
        declaredAt: Int = #line
    ) {
        self.file = file
        self.id = id
        self.heading = heading
        self.reason = reason
        self.declaredIn = declaredIn
        self.declaredAt = declaredAt
    }

    /// Whether a reference to `id` in `file` is this entry's own declaration, which names the ID
    /// it allows and is not a use of it.
    func isDeclaration(of id: String, in file: String) -> Bool {
        id == self.id && file == "Sources/" + declaredIn
    }

    /// Whether this entry covers `id` in `file` at a line under `heading`.
    func covers(id: String, file: String, heading: String?) -> Bool {
        guard id == self.id, file == self.file else { return false }
        guard let required = self.heading else { return true }
        return heading?.hasPrefix(required) ?? false
    }
}
