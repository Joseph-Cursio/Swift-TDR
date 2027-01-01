/// One test row after classification (CL-1): exactly one class, plus flags.
public struct ClassifiedRow: Hashable, Sendable, Codable {
    /// The row's identity: the head key when the test exists at head, else the base key.
    public var key: TestKey
    public var baseKey: TestKey?
    public var headKey: TestKey?
    public var changeClass: ChangeClass
    /// For `modified-assertive` only.
    public var direction: AssertionDirection?
    /// Why the comparator chose the class (CL-3), e.g. `operator == → <=`.
    public var reasons: [String]
    /// How base and head were paired; `nil` for New and Dropped (ID-6, D1).
    public var match: TestMatch?
    /// Newly added silence markers, for Silenced rows (SW-15).
    public var silenceMarkers: [String]
    /// What made the row Support-affected; also kept on Modified rows (D3, NZ-1).
    public var supportCauses: [SupportCause]
    public var caseDelta: CaseDelta?
    public var links: [RowLink]
    public var framework: String
    /// The head file when present, else the base file.
    public var file: String
    public var flags: Set<RowFlag>
    /// `count:` budgets of the head version's property checks, else the base version's (D16).
    public var trialBudgets: [Int?]
    /// E119: the declaration's lines at the base and at head, which tell apart rows that share a key after
    /// ID-3's tie-breaker. Set by classification and never encoded.
    public var baseSpan: LineSpan?
    public var headSpan: LineSpan?
    /// E106: for a Modified or Silenced row, the other files that declare a helper this change edits or adds and the
    /// test folds or calls, sorted. Set by classification and never encoded.
    public var changedHelperFiles: [String] = []
    /// E125: the row's support causes are only what the moved test reaches now (#42), and no support changed. Set by
    /// classification and never encoded.
    public var isSupportReachedByMove = false
    /// E139: the functions, each with its file, that calls in place of the test's assertions lead to. Set by
    /// classification and never encoded.
    public var checksMovedInto: [String] = []
    /// E141: for a Silenced row, the head version is plainly switched off and the base version is not. Set by
    /// classification and never encoded.
    public var isSwitchedOff = false
    /// E142: for a Dropped row, the new tests that may have replaced it, sorted. Never encoded: it is no link (D14).
    public var possibleReplacements: [TestKey] = []
    /// E142: for a test that is no longer discoverable and whose body is unchanged, the tests of its suite that reach
    /// that body at head, sorted. Never encoded.
    public var callersOfItsBody: [TestKey] = []

    public init(
        key: TestKey,
        baseKey: TestKey?,
        headKey: TestKey?,
        changeClass: ChangeClass,
        framework: String,
        file: String,
        direction: AssertionDirection? = nil,
        reasons: [String] = [],
        match: TestMatch? = nil,
        silenceMarkers: [String] = [],
        supportCauses: [SupportCause] = [],
        caseDelta: CaseDelta? = nil,
        links: [RowLink] = [],
        flags: Set<RowFlag> = [],
        trialBudgets: [Int?] = [],
        baseSpan: LineSpan? = nil,
        headSpan: LineSpan? = nil,
        changedHelperFiles: [String] = []
    ) {
        self.key = key
        self.baseKey = baseKey
        self.headKey = headKey
        self.changeClass = changeClass
        self.direction = direction
        self.reasons = reasons
        self.match = match
        self.silenceMarkers = silenceMarkers
        self.supportCauses = supportCauses
        self.caseDelta = caseDelta
        self.links = links
        self.framework = framework
        self.file = file
        self.flags = flags
        self.trialBudgets = trialBudgets
        self.baseSpan = baseSpan
        self.headSpan = headSpan
        self.changedHelperFiles = changedHelperFiles
    }

    /// Which row this is, as ``MatrixRow/identity`` spells it: rows can share a key (E119).
    public var identity: RowIdentity {
        RowIdentity(key: key, baseSpan: baseSpan, headSpan: headSpan)
    }

    private enum CodingKeys: String, CodingKey {
        case key, baseKey, headKey, changeClass = "class", direction, reasons, match, silenceMarkers
        case supportCauses, caseDelta, links, framework, file, flags, trialBudgets
    }

    // Explicit so `flags` encodes in a fixed order (NFR-1).
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(key, forKey: .key)
        try container.encodeIfPresent(baseKey, forKey: .baseKey)
        try container.encodeIfPresent(headKey, forKey: .headKey)
        try container.encode(changeClass, forKey: .changeClass)
        try container.encodeIfPresent(direction, forKey: .direction)
        try container.encode(reasons, forKey: .reasons)
        try container.encodeIfPresent(match, forKey: .match)
        try container.encode(silenceMarkers, forKey: .silenceMarkers)
        try container.encode(supportCauses, forKey: .supportCauses)
        try container.encodeIfPresent(caseDelta, forKey: .caseDelta)
        try container.encode(links, forKey: .links)
        try container.encode(framework, forKey: .framework)
        try container.encode(file, forKey: .file)
        try container.encode(flags.map(\.rawValue).sorted(), forKey: .flags)
        try container.encode(trialBudgets, forKey: .trialBudgets)
    }
}
