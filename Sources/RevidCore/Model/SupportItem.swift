/// One non-test declaration in a test-target file (D9).
public struct SupportItem: Hashable, Sendable, Codable {
    public enum Kind: String, Hashable, Sendable, Codable {
        /// A helper, stored property, `setUp`/`tearDown`, `init`, global: any non-test declaration.
        case declaration
        /// The attribute list of a suite type (`@Suite(.serialized)`). Ignored when that
        /// suite exists on only one side (D9).
        case suiteAttributes = "suite-attributes"
    }

    /// The test target's module.
    public var module: String
    public var file: String
    public var kind: Kind
    /// The enclosing suite path; for `suiteAttributes`, the suite the attributes belong to.
    public var suitePath: [String]
    /// Normalised token text of the declaration (trivia stripped, so formatting is not a change).
    public var text: String

    public init(module: String, file: String, kind: Kind, suitePath: [String], text: String) {
        self.module = module
        self.file = file
        self.kind = kind
        self.suitePath = suitePath
        self.text = text
    }
}
