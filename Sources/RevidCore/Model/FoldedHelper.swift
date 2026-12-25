/// E106 (CL-3, D9): one assertion helper whose body counts as part of a test's body: a function
/// declared in the test's own suite type (or an extension of it) that only that suite's tests
/// call, directly, at both revisions. Language-neutral: the profile decides what qualifies.
public struct FoldedHelper: Hashable, Sendable, Codable {
    /// The helper's name spelled with its suite path, `Suite.Nested.name`.
    public var name: String
    /// The file that declares it, relative to the package root.
    public var file: String
    /// The declaration's lines: a failure inside them reads as the test's own assertion
    /// (NO-3, amended E8), and a diagnostic inside them as the test's own (SW-11, EX-4).
    public var span: LineSpan
    /// SHA-256 over the whole trivia-stripped declaration, its `#if` chain included, so a changed
    /// default argument or constraint is seen; it names the helper in CL-3's reasons.
    public var textHash: String

    /// The helper's name without its suite path.
    var baseName: String { name.split(separator: ".").last.map(String.init) ?? name }

    public init(name: String, file: String, span: LineSpan, textHash: String) {
        self.name = name
        self.file = file
        self.span = span
        self.textHash = textHash
    }
}
