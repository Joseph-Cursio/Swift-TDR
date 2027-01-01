/// One assertion in a test body, normalised by the profile (SW-16).
///
/// Profiles map their native assertion forms onto this shape so the body
/// comparison (CL-3) can read expected values, relation, tolerance and
/// requirement strength without knowing the language.
public struct AssertionFact: Hashable, Sendable, Codable {
    /// Whether a failure stops the test.
    public enum Strength: String, Hashable, Sendable, Codable {
        /// Records the failure and continues (`#expect`, `XCTAssert*`).
        case expect
        /// Stops the test on failure (`#require`, `XCTUnwrap`).
        case require
    }

    /// The native form, e.g. `#expect`, `XCTAssertEqual`. Informational.
    public var kind: String
    public var strength: Strength
    /// The normalised relation: a comparison operator (`==`, `!=`, `<`, `<=`, `>`, `>=`),
    /// or `truth`, `false`, `nil`, `not-nil`, `throws`, `no-throw`, `fail`, `identical`,
    /// or `opaque` for an unrecognised assertion-like call (D12).
    public var relation: String
    /// Literal operands: the expected values. Normalised token text.
    public var expected: [String]
    /// The non-literal operand text, canonical, with locals as `⟨id⟩` placeholders into
    /// ``BodyFacts/bindings``. Part of the comparison signature only when there is no
    /// expected literal (D12).
    public var subject: String
    /// D12: ``subject`` with its literals masked, as a local's ``LocalBindingFact/definition`` has them. Read only by
    /// the comparator, never encoded.
    public var subjectDefinition = ""
    /// `accuracy:` or equivalent, as normalised text.
    public var tolerance: String?
    /// Inside at least one condition within the test body (SW-16a, D12): `conditionDepth > 0`.
    public var isConditional: Bool
    /// D12: the number of enclosing conditions between the assertion and the test body (an `if`
    /// body or `else`, a `guard` body, a `switch` case, an `#if` clause, a `for … where` clause,
    /// and code that may never run). A deeper assertion is looser. Defaults to 1 for a
    /// conditional assertion and 0 otherwise.
    public var conditionDepth: Int
    /// Inside a `do` block whose `catch` clauses swallow the error (SW-16a).
    public var isSwallowed: Bool
    /// Inside the body of a `withKnownIssue`, where a failure doesn't fail the test (D12, E127).
    public var isInKnownIssue: Bool

    private enum CodingKeys: String, CodingKey {
        case kind, strength, relation, expected, subject, tolerance, isConditional, conditionDepth, isSwallowed
        case isInKnownIssue
    }

    public init(
        kind: String,
        strength: Strength,
        relation: String,
        expected: [String],
        subject: String,
        tolerance: String?,
        isConditional: Bool,
        isSwallowed: Bool,
        conditionDepth: Int? = nil,
        isInKnownIssue: Bool = false
    ) {
        self.kind = kind
        self.strength = strength
        self.relation = relation
        self.expected = expected
        self.subject = subject
        self.tolerance = tolerance
        self.isConditional = isConditional
        self.isSwallowed = isSwallowed
        self.conditionDepth = conditionDepth ?? (isConditional ? 1 : 0)
        self.isInKnownIssue = isInKnownIssue
    }

    /// Decodes a fact; one written without `conditionDepth` takes it from `isConditional`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(String.self, forKey: .kind)
        strength = try container.decode(Strength.self, forKey: .strength)
        relation = try container.decode(String.self, forKey: .relation)
        expected = try container.decode([String].self, forKey: .expected)
        subject = try container.decode(String.self, forKey: .subject)
        tolerance = try container.decodeIfPresent(String.self, forKey: .tolerance)
        isConditional = try container.decode(Bool.self, forKey: .isConditional)
        isSwallowed = try container.decode(Bool.self, forKey: .isSwallowed)
        conditionDepth = try container.decodeIfPresent(Int.self, forKey: .conditionDepth) ?? (isConditional ? 1 : 0)
        isInKnownIssue = try container.decodeIfPresent(Bool.self, forKey: .isInKnownIssue) ?? false
    }
}
