/// A file's text and the path it is reported under.
public struct SourceText: Sendable {
    /// Path relative to the linted root.
    public let path: String
    /// The whole file.
    public let text: String
    /// What kind of file it is.
    public let role: FileRole

    /// Creates a source text.
    public init(path: String, text: String, role: FileRole) {
        self.path = path
        self.text = text
        self.role = role
    }
}
