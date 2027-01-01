/// The argument collections of a parameterised test (ID-4, D8).
public struct ArgumentsFacts: Hashable, Sendable, Codable {
    /// Every argument collection as normalised token text. A change is Modified-input (D8).
    public var text: String
    /// The static case count, or `nil` when not every collection is an array literal.
    public var caseCount: Int?
    /// Element texts of a single array-literal collection, else `nil`.
    public var caseValues: [String]?
    /// E138: each case by its exact tokens: an element of the one written-out list, or a pair of two lists or of a
    /// `zip`. `nil` when they aren't written out. Read only by classification and never encoded (ID-1).
    public var cases: [String]?
    /// E138: the tokens of the test's parameter list, which says what each value means. Never encoded either.
    public var parameters: String?
    /// E149: the test's parameters in order, and the hash of its body with each use of one written as its position, so
    /// that a renamed parameter reads the same. Never encoded.
    public var declared: [TestParameter] = []
    public var positionalBody = ""

    public init(
        text: String, caseCount: Int?, caseValues: [String]?, cases: [String]? = nil, parameters: String? = nil
    ) {
        self.text = text
        self.caseCount = caseCount
        self.caseValues = caseValues
        self.cases = cases
        self.parameters = parameters
    }

    private enum CodingKeys: String, CodingKey {
        case text, caseCount, caseValues
    }
}
