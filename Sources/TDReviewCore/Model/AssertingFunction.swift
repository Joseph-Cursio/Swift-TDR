/// E139: what the test target declares under one name, where a declaration holds an assertion.
public struct AssertingFunction: Hashable, Sendable, Codable {
    /// The files that declare one, a file once for each, in path order.
    public var files: [String]
    /// SHA-256 over the declarations without their name, so that a renamed function has the same one.
    public var textHash: String

    public init(files: [String], textHash: String) {
        self.files = files
        self.textHash = textHash
    }
}
