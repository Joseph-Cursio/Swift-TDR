/// One test in a revision's static inventory (ID-1), as a profile's
/// `inventory(tree)` operation reports it.
///
/// Not yet carried (later M1 work): the context hash and its member list
/// (SW-14), the assertion set (SW-16), silence markers (SW-15), and the
/// config-dependent flag (CL-6).
public struct InventoryEntry: Hashable, Sendable, Codable {
    public var key: TestKey
    /// Path relative to the tree root.
    public var file: String
    public var span: LineSpan
    /// The test framework, as the profile names it (Swift: `swift-testing`, `xctest`).
    public var framework: String
    /// Hash of the body's tokens with trivia stripped (SW-13).
    public var bodyHash: String
    /// Trait or attribute arguments as normalised source text, e.g. `.disabled("flaky")`.
    public var traits: [String]
    /// Whether the test is parameterised; v1 gives it one row (ID-4).
    public var isParameterized: Bool
    public var flags: Set<RowFlag>

    public init(
        key: TestKey,
        file: String,
        span: LineSpan,
        framework: String,
        bodyHash: String,
        traits: [String] = [],
        isParameterized: Bool = false,
        flags: Set<RowFlag> = []
    ) {
        self.key = key
        self.file = file
        self.span = span
        self.framework = framework
        self.bodyHash = bodyHash
        self.traits = traits
        self.isParameterized = isParameterized
        self.flags = flags
    }

    private enum CodingKeys: String, CodingKey {
        case key, file, span, framework, bodyHash, traits, isParameterized, flags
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
        try container.encode(traits, forKey: .traits)
        try container.encode(isParameterized, forKey: .isParameterized)
        try container.encode(flags.map(\.rawValue).sorted(), forKey: .flags)
    }
}
