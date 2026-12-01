/// One test in a revision's static inventory (ID-1), as a profile's
/// `inventory(tree)` operation reports it.
///
/// Not yet carried: the context hash and its member list (SW-14).
public struct InventoryEntry: Hashable, Sendable, Codable {
    public var key: TestKey
    /// Path relative to the package root.
    public var file: String
    public var span: LineSpan
    /// The test framework, as the profile names it (Swift: `swift-testing`, `xctest`).
    public var framework: String
    /// Hash of the body's tokens with trivia stripped (SW-13). Empty bodies hash
    /// like any other; see ``isEmptyBody``.
    public var bodyHash: String
    /// The body has no tokens between its braces. Never matched by hash (D2).
    public var isEmptyBody: Bool
    /// Every trait argument as display text, silencing ones included (D7), e.g.
    /// `.tags(.ledger)`, `.enabled(if: isCI)`. The display name and `arguments:` are not traits.
    public var traits: [String]
    /// Silence markers present on this test, including ones inherited from enclosing
    /// suites (SW-15, D4), e.g. `disabled`, `enabled-if`, `with-known-issue`.
    public var silenceMarkers: [String]
    /// Argument collections when the test is parameterised.
    public var arguments: ArgumentsFacts?
    public var body: BodyFacts
    public var flags: Set<RowFlag>

    /// Whether the test is parameterised; v1 gives it one row (ID-4).
    public var isParameterized: Bool { arguments != nil }

    public init(
        key: TestKey,
        file: String,
        span: LineSpan,
        framework: String,
        bodyHash: String,
        isEmptyBody: Bool = false,
        traits: [String] = [],
        silenceMarkers: [String] = [],
        arguments: ArgumentsFacts? = nil,
        body: BodyFacts = BodyFacts(),
        flags: Set<RowFlag> = []
    ) {
        self.key = key
        self.file = file
        self.span = span
        self.framework = framework
        self.bodyHash = bodyHash
        self.isEmptyBody = isEmptyBody
        self.traits = traits
        self.silenceMarkers = silenceMarkers
        self.arguments = arguments
        self.body = body
        self.flags = flags
    }

    private enum CodingKeys: String, CodingKey {
        case key, file, span, framework, bodyHash, isEmptyBody, traits, silenceMarkers, arguments, body, flags
    }

    // Explicit so `flags` encodes in a fixed order: output must be byte-identical
    // across runs (NFR-1), and a Set's iteration order is not.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(key, forKey: .key)
        try container.encode(file, forKey: .file)
        try container.encode(span, forKey: .span)
        try container.encode(framework, forKey: .framework)
        try container.encode(bodyHash, forKey: .bodyHash)
        try container.encode(isEmptyBody, forKey: .isEmptyBody)
        try container.encode(traits, forKey: .traits)
        try container.encode(silenceMarkers, forKey: .silenceMarkers)
        try container.encodeIfPresent(arguments, forKey: .arguments)
        try container.encode(body, forKey: .body)
        try container.encode(flags.map(\.rawValue).sorted(), forKey: .flags)
    }
}
