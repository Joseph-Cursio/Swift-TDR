/// FI-4 and E34: the invariants a rule table must hold before it is used. Each failure throws
/// ``RuleTableError``, so a broken table never evaluates a row.
public enum RuleTableValidator {
    /// §6.5: the only rules that name a declared outcome.
    public static let declaredRules: Set<RuleID> = [.u06, .u09, .u10, .n05, .n06, .n07, .x05]
    /// E127: the rules whose P doesn't take a known issue, since U10, N3, N6 or N7 judges it.
    public static let withoutKnownIssues: Set<RuleID> = [.u01, .n01, .n1i, .n02, .n07]
    /// §7.7: the only rules that name `D`.
    public static let dRules: Set<RuleID> = [.u08, .n02, .n07, .m06, .m07, .m08, .m10, .m11, .x03]
    /// TQ-1's discriminators: they read no cross-row fact, so the claimed hunks are the same in
    /// both passes (E46).
    public static let discriminators: Set<RuleID> = [.n01, .n06, .m03, .m05, .m10]
    /// Rules scoped to new or modified rows that TQ-1 does not bucket.
    public static let unbucketed: Set<RuleID> = [.u07, .h01, .b01, .z01, .gate]
    /// §11.2's flag → rule map.
    public static let capabilityRules: [Requirement: Set<RuleID>] = [
        .reportsSkipped: [.u06, .u09, .n05, .x05],
        .reportsExpectedFailure: [.u10, .n06, .n07],
        .reportsXPass: [.u07],
        .assertionSite: [.n01, .n06],
        .notRandomised: [.s04, .s05],
    ]

    /// FI-4: throws ``RuleTableError`` at the first invariant `specs` breaks.
    public static func validate(_ specs: [RuleSpec]) throws(RuleTableError) {
        try checkIdentity(specs)
        for spec in specs {
            try checkSpec(spec)
        }
        try checkNamed(specs)
        try checkCapabilities(specs)
    }

    /// Invariant 1: one spec per rule; texts present and free of deny-listed wording (FI-6, FI-9).
    static func checkIdentity(_ specs: [RuleSpec]) throws(RuleTableError) {
        let ids = specs.map(\.id)
        guard Set(ids).count == ids.count else {
            throw RuleTableError("a rule has more than one spec")
        }
        let missing = RuleID.tableRules.filter { !ids.contains($0) }
        guard missing.isEmpty, !ids.contains(.gate) else {
            throw RuleTableError(
                "specs must cover every §7.7 rule and never 'gate'; missing \(missing.map(\.rawValue))"
            )
        }
    }

    /// Invariants 1, 2, 5, 6, 7, 9 and 10 for one spec.
    static func checkSpec(_ spec: RuleSpec) throws(RuleTableError) {
        let id = spec.id.rawValue
        for text in [spec.text.title, spec.text.whyFlagged, spec.text.whyBenign] {
            guard !text.isEmpty else {
                throw RuleTableError("\(id) has an empty text (FI-6)")
            }
            if let phrase = DenyList.violations(in: text).first {
                throw RuleTableError("\(id) uses the deny-listed phrase '\(phrase)' (FI-9)")
            }
        }
        for changeClass in spec.scope.classes {
            let resolved = ResolvedRule.resolve(spec, for: changeClass)
            guard resolved.alternatives.count >= spec.pattern.alternatives.count else {
                throw RuleTableError("\(id) names a cell \(changeClass.rawValue) rows do not read")
            }
        }
        if spec.predicates.contains(.harnessOrInfra), spec.id != .h01 {
            throw RuleTableError("only H1 may name HARNESS-INCOMPATIBLE or INFRA")
        }
        if spec.predicates.contains(.xpass), spec.id != .u07 {
            throw RuleTableError("only U7 may name XPASS")
        }
        if discriminators.contains(spec.id), !spec.facts.isEmpty || spec.escalation != nil {
            throw RuleTableError("\(id) is a discriminator and must read no cross-row fact (E46)")
        }
        if let escalation = spec.escalation, escalation.level >= spec.level {
            throw RuleTableError("\(id) escalates to a level that is not more severe")
        }
        try checkBucket(spec)
    }

    /// Invariants 9 and 10.
    static func checkBucket(_ spec: RuleSpec) throws(RuleTableError) {
        let id = spec.id.rawValue
        let testQualityClasses = spec.scope.classes.filter { changeClass in
            changeClass == .new || changeClass.isModified || changeClass == .expectationRerecorded
        }
        if !testQualityClasses.isEmpty, spec.bucket == nil, !unbucketed.contains(spec.id) {
            throw RuleTableError("\(id) applies to new or modified rows but has no TQ-1 bucket")
        }
        if let bucket = spec.bucket, !bucket.rules.contains(spec.id) {
            throw RuleTableError("\(id) is not in TQ-1's list for bucket \(bucket.rawValue)")
        }
        let edits = spec.facts.contains { fact in
            if case .edit = fact { return true }
            return false
        }
        if edits, ![.m01, .m02, .m2s].contains(spec.id) {
            throw RuleTableError("only M1, M2 and M2s read the edit kind")
        }
    }

    /// Invariants 3 and 4: the rules naming declared outcomes and `D` are exactly §6.5's and §7.7's, and those
    /// that leave a known issue to another rule are E127's.
    static func checkNamed(_ specs: [RuleSpec]) throws(RuleTableError) {
        let declared = Set(specs.filter { $0.predicates.contains(where: \.namesDeclared) }.map(\.id))
        guard declared == declaredRules else {
            throw RuleTableError("rules naming SKIPPED or XFAIL must be exactly U6, U9, U10, N5, N6, N7, X5 (§6.5)")
        }
        let without = Set(specs.filter { !$0.knownIssueAsPass }.map(\.id))
        guard without == withoutKnownIssues else {
            throw RuleTableError("rules whose P takes no known issue must be exactly U1, N1, N1i, N2, N7 (E127)")
        }
        let dNaming = Set(specs.filter { $0.predicates.contains(where: \.namesD) }.map(\.id))
        guard dNaming == dRules else {
            throw RuleTableError("rules naming D must be exactly U8, N2, N7, M6, M7, M8, M10, M11, X3 (§7.7)")
        }
    }

    /// Invariant 8: each capability flag disables exactly §11.2's rules.
    static func checkCapabilities(_ specs: [RuleSpec]) throws(RuleTableError) {
        for requirement in capabilityRules.keys.sorted() {
            let expected = capabilityRules[requirement] ?? []
            let requiring = specs.filter { spec in
                spec.requires.contains(requirement)
                    || spec.pattern.alternatives.contains { $0.requires.contains(requirement) }
            }
            let found = Set(requiring.map(\.id))
            guard found == expected else {
                throw RuleTableError(
                    "rules requiring \(requirement.rawValue) must be \(expected.map(\.rawValue).sorted()) (§11.2)"
                )
            }
        }
    }
}
