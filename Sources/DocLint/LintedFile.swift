/// A file the linter reads, by path relative to the root, with its role.
public struct LintedFile: Hashable, Sendable {
    /// Path relative to the linted root.
    public let path: String
    /// What kind of file it is.
    public let role: FileRole

    /// Creates a linted file.
    public init(path: String, role: FileRole) {
        self.path = path
        self.role = role
    }
}
