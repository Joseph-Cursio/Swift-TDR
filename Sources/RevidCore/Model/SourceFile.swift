/// A source file handed to the profile: path relative to the package root, and contents.
public struct SourceFile: Hashable, Sendable {
    public var path: String
    public var contents: String

    public init(path: String, contents: String) {
        self.path = path
        self.contents = contents
    }
}
