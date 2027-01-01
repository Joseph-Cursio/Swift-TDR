/// EX-4 (E145): a test that load-failure repair left out of its file, so that the rest of the file compiles.
public struct LeftOutTest: Hashable, Sendable, Codable {
    /// The test, as its row names it.
    public var test: String
    /// Path relative to the package root.
    public var file: String

    public init(test: String, file: String) {
        self.test = test
        self.file = file
    }

    /// By file, then test.
    static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        (lhs.file, lhs.test) < (rhs.file, rhs.test)
    }
}
