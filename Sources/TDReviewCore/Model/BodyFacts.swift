/// What the profile extracted from one test body for CL-3's comparison.
public struct BodyFacts: Hashable, Sendable, Codable {
    /// Assertions in source order.
    public var assertions: [AssertionFact]
    /// `try?` expressions outside assertion arguments (SW-16a).
    public var tryOptionalCount: Int
    /// `return` statements (including `guard … else { return }`) that come before the
    /// last assertion, outside closures and nested functions (SW-16a).
    public var earlyExitCount: Int
    /// Literal tokens in source order, excluding expected values and assertion
    /// messages (D13).
    public var inputLiterals: [String]
    /// `count:` of each `propertyCheck` call, `nil` when absent or not an integer literal (D16).
    public var trialBudgets: [Int?]
    /// The body did not parse cleanly; comparisons involving it are `unknown` (D12).
    public var hasSyntaxErrors: Bool
    /// Local bindings that subjects, expected values and input literals refer to by
    /// `⟨id⟩` placeholder (D12).
    public var bindings: [LocalBindingFact]
    /// D13: the ids of the ``bindings`` that stand for a single literal, once for each use as an input (not in an
    /// assertion's message, nor as its expected value), in source order. Read only by the comparator, never encoded.
    public var literalReads: [Int] = []
    /// E139: ``earlyExitCount`` with the calls of helpers that hold an assertion counted as assertions too. Read only
    /// by the comparator, never encoded.
    public var earlyExitsBeforeCalls = 0

    /// E148: where each of ``inputLiterals`` stands, by its index, and the range that it is a bound of, as `1...3` for
    /// the 1 and the 3. Read only by the comparator, never encoded.
    public var literalPlaces: [Int: LiteralPlace] = [:]
    public var literalRanges: [Int: LiteralRange] = [:]

    private enum CodingKeys: String, CodingKey {
        case assertions, tryOptionalCount, earlyExitCount, inputLiterals, trialBudgets, hasSyntaxErrors, bindings
    }

    public init(
        assertions: [AssertionFact] = [],
        tryOptionalCount: Int = 0,
        earlyExitCount: Int = 0,
        inputLiterals: [String] = [],
        trialBudgets: [Int?] = [],
        hasSyntaxErrors: Bool = false,
        bindings: [LocalBindingFact] = []
    ) {
        self.assertions = assertions
        self.tryOptionalCount = tryOptionalCount
        self.earlyExitCount = earlyExitCount
        self.inputLiterals = inputLiterals
        self.trialBudgets = trialBudgets
        self.hasSyntaxErrors = hasSyntaxErrors
        self.bindings = bindings
    }
}
