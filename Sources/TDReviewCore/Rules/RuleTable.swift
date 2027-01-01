/// The validated rule table (FI-1, FI-4, E34), resolved per class.
public struct RuleTable: Sendable {
    /// In ``RuleID`` order.
    public let specs: [RuleSpec]
    private let byClass: [ChangeClass: [ResolvedRule]]

    /// The standard §7.7 table, validated once.
    public static func standard() throws(RuleTableError) -> Self {
        try standardTable.get()
    }

    private static let standardTable = Result<Self, RuleTableError> { () throws(RuleTableError) in
        try validated(standardSpecs)
    }

    /// Every family's specs, in ``RuleID`` order.
    public static var standardSpecs: [RuleSpec] {
        (UnchangedRules.specs + SupportRules.specs + NewRules.specs + ModifiedRules.specs + RemovedRules.specs
            + CrossCuttingRules.specs).sorted { $0.id < $1.id }
    }

    /// Validates `specs` (``RuleTableValidator``) and resolves them per class.
    public static func validated(_ specs: [RuleSpec]) throws(RuleTableError) -> Self {
        try RuleTableValidator.validate(specs)
        return Self(unchecked: specs)
    }

    /// A table that skips validation: for tests that need a deliberately reduced table (Z1).
    public init(unchecked specs: [RuleSpec]) {
        self.specs = specs.sorted { $0.id < $1.id }
        var resolvedByClass: [ChangeClass: [ResolvedRule]] = [:]
        for changeClass in ChangeClass.allCases {
            resolvedByClass[changeClass] = self.specs
                .filter { $0.scope.classes.contains(changeClass) }
                .map { ResolvedRule.resolve($0, for: changeClass) }
        }
        self.byClass = resolvedByClass
    }

    /// The row rules of `changeClass`, in ``RuleID`` order.
    public func resolved(for changeClass: ChangeClass) -> [ResolvedRule] {
        byClass[changeClass] ?? []
    }

    /// The spec of `id`.
    public func spec(_ id: RuleID) -> RuleSpec? {
        specs.first { $0.id == id }
    }
}
