/// One test in a revision's static inventory (ID-1), as a profile's
/// `inventory(tree)` operation reports it.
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
    /// ID-1, SW-14: what the test may reach outside its body, spelled by ``ContextMember``:
    /// its suite's setUp/tearDown, init/deinit and stored properties, the suite attribute
    /// lists, its traits, the helpers its syntactic call graph reaches and the resources it
    /// names by literal. Sorted and deduplicated (NFR-1). Read only by `--support-scope
    /// callgraph` (CL-2).
    public var contextMembers: [String]
    /// ID-1, SW-14: SHA-256 over the members with their trivia-stripped texts, so a change to
    /// any member changes it while ``bodyHash`` stays. Empty when the profile did not compute it.
    public var contextHash: String
    /// E106 (CL-3): the assertion helpers counted in this test's body, set by classification only
    /// when both revisions agree on them. Not part of ID-1: never encoded, so `td-review inventory`
    /// output is unchanged, and ``bodyHash`` stays the declaration's own (ID-5, D6 pair on it).
    public var fold: AssertionFold?
    /// D9 (#42): the support declarations the test reaches, each name resolved from where the test is declared, sorted.
    /// Read only by classification (``SupportReachChange``) and, like ``fold``, never encoded.
    public var reachedSupport: [ReachedSupport] = []
    /// E141: those of ``silenceMarkers`` by which the source alone shows that the test never runs: a `.disabled` with
    /// no condition, a literal condition, or code that is never compiled. The markers don't tell those from a real
    /// condition. Sorted, each once. Never encoded.
    public var switchedOffBy: [String] = []
    /// E147: a `.disabled(why)` for which the source doesn't show whether it has a condition. Never encoded.
    public var mayBeSwitchedOff = false
    /// E138: the imports of the file that declares the test, sorted by text. Read only by classification, and never
    /// encoded.
    public var imports: [FileImport] = []

    /// E141: plainly switched off.
    public var isSwitchedOff: Bool { !switchedOffBy.isEmpty }

    /// Whether the test is parameterised; v1 gives it one row (ID-4).
    public var isParameterized: Bool { arguments != nil }

    /// CL-3, E106: the hash that decides Modified: the fold's when the test folds a helper, else
    /// ``bodyHash``.
    public var foldedBodyHash: String { fold?.hash ?? bodyHash }

    /// CL-3, E106: the facts the comparator reads: the fold's composite body, else ``body``.
    public var comparedBody: BodyFacts { fold?.body ?? body }

    /// The entry without its fold: the test's own text and, unless `keepingMarkers`, its own markers. What the
    /// helper says is then read through ``reachedSupport``, which holds it either way.
    func unfolded(keepingMarkers: Bool) -> Self {
        guard let fold else {
            return self
        }
        var entry = self
        entry.fold = nil
        entry.flags.remove(.foldedHelper)
        if !keepingMarkers {
            entry.silenceMarkers = silenceMarkers.removingOccurrences(of: fold.silenceMarkers).sorted()
        }
        return entry
    }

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
        flags: Set<RowFlag> = [],
        contextMembers: [String] = [],
        contextHash: String = "",
        fold: AssertionFold? = nil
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
        self.contextMembers = Array(Set(contextMembers)).sorted()
        self.contextHash = contextHash
        self.fold = fold
    }

    private enum CodingKeys: String, CodingKey {
        case key, file, span, framework, bodyHash, isEmptyBody, traits, silenceMarkers, arguments, body, flags
        case contextMembers, contextHash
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
        try container.encode(contextMembers, forKey: .contextMembers)
        try container.encode(contextHash, forKey: .contextHash)
    }
}
