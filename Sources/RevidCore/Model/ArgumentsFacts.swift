/// The argument collections of a parameterised test (ID-4, D8).
public struct ArgumentsFacts: Hashable, Sendable, Codable {
    /// Every argument collection as normalised token text. A change is Modified-input (D8).
    public var text: String
    /// The static case count, or `nil` when not every collection is an array literal.
    public var caseCount: Int?
    /// Element texts of a single array-literal collection, else `nil`.
    public var caseValues: [String]?

    public init(text: String, caseCount: Int?, caseValues: [String]?) {
        self.text = text
        self.caseCount = caseCount
        self.caseValues = caseValues
    }
}
