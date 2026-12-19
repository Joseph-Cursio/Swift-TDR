/// A test's identity (§6.3): `(target/module, suite path, test name, case key)`.
///
/// It never includes source location (ID-2). When a key collides once location
/// is removed, the file path is added as a tie-breaker and the row is flagged
/// `location-dependent` (ID-3); see ``IdentityResolver``.
public struct TestKey: Hashable, Sendable, Codable, Comparable {
    public var module: String
    /// Enclosing suites, outermost first. Empty for a free function.
    public var suitePath: [String]
    /// Function name with argument labels, e.g. `formatsZeroAmount()` or `rounds(value:)`.
    public var name: String
    /// v1 gives parameterised tests one row (ID-4), so this stays `nil` until `case_identity` (P2).
    public var caseKey: String?
    /// Set only when needed to break a collision (ID-3).
    public var tieBreakerFile: String?

    public init(
        module: String,
        suitePath: [String],
        name: String,
        caseKey: String? = nil,
        tieBreakerFile: String? = nil
    ) {
        self.module = module
        self.suitePath = suitePath
        self.name = name
        self.caseKey = caseKey
        self.tieBreakerFile = tieBreakerFile
    }

    /// The key without ID-3's tie-breaker: the module, suite path, name and case a runner can name.
    public var withoutTieBreaker: Self {
        var bare = self
        bare.tieBreakerFile = nil
        return bare
    }

    /// `Module.Suite.Nested/name`, the display form used in reports.
    public var description: String {
        var text = ([module] + suitePath).joined(separator: ".") + "/" + name
        if let caseKey { text += "[\(caseKey)]" }
        if let tieBreakerFile { text += " (\(tieBreakerFile))" }
        return text
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.description < rhs.description
    }
}
