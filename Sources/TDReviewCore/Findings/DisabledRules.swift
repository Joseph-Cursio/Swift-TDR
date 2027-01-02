/// NO-4, EX-1, E39, E40: the rules this run leaves unevaluated, as RP-1 lists them.
public enum DisabledRules {
    /// NO-4, EX-1: the disabled rules with their scope and reason, sorted.
    public static func list(rows: [MatrixRow], context: FindingsContext) -> [DisabledRule] {
        var disabled = [
            DisabledRule(rules: [.c1a, .c1b, .c05], scope: "all", reason: DisabledRule.noCoverage),
            DisabledRule(rules: [.c04], scope: "coverage arm", reason: DisabledRule.noCoverage),
        ]
        if case .notBuilt(let reason) = context.linkage.state {
            disabled.append(DisabledRule(
                rules: [.x1r], scope: "all",
                reason: "static linkage not built (\(reason)): every dropped P→R reads X1; N3 and X3 are not raised"
            ))
        }
        if case .notBuilt(let reason) = context.linkage.state {
            let why = "static linkage not built (\(reason))"
            disabled.append(DisabledRule(rules: [.c04], scope: "static arm", reason: why))
        } else if context.linkage.moduleReach == nil {
            disabled.append(DisabledRule(rules: [.c04], scope: "static arm", reason: "no static manifest layout"))
        } else if context.linkage.hunks.allSatisfy({ $0.module == nil }) {
            let place = context.outsidePaths.isEmpty ? "" : " in this package"
            let reason = "no production module touched" + place
            disabled.append(DisabledRule(rules: [.c04], scope: "static arm", reason: reason))
        }
        let frameworks = Array(Set(rows.map(\.framework))).sorted()
        for framework in frameworks {
            let flags = context.flags(for: framework)
            var rules: [RuleID] = []
            for requirement in Requirement.capabilities where !has(flags, requirement) {
                rules += RuleTableValidator.capabilityRules[requirement] ?? []
            }
            if !rules.isEmpty {
                let known = context.knows(framework) ? "" : "; channel unknown, read as lossy"
                disabled.append(DisabledRule(
                    rules: rules, scope: "\(framework) rows",
                    reason: "its channel does not report " + missing(flags).joined(separator: ", ") + known
                ))
            }
        }
        disabled += tierRules(context.tier)
        return disabled.sorted()
    }

    static func has(_ flags: CapabilityFlags, _ requirement: Requirement) -> Bool {
        switch requirement {
        case .reportsSkipped: flags.reportsSkipped
        case .reportsExpectedFailure: flags.reportsExpectedFailure
        case .reportsXPass: flags.reportsXPass
        case .assertionSite: flags.assertionSite
        default: true
        }
    }

    static func missing(_ flags: CapabilityFlags) -> [String] {
        var names: [String] = []
        if !flags.reportsSkipped { names.append("skips") }
        if !flags.reportsExpectedFailure { names.append("expected failures") }
        if !flags.reportsXPass { names.append("XPASS") }
        if !flags.assertionSite { names.append("failure sites") }
        return names
    }

    /// E39: per class, the rules the tier cannot evaluate. Rules reading R11 alone still run.
    static func tierRules(_ tier: Tier) -> [DisabledRule] {
        let missing = Arm.allCases.filter { !tier.arms.contains($0) }
        guard !missing.isEmpty else {
            return []
        }
        let arms = missing.map(\.rawValue).joined(separator: ", ")
        let reason = "not evaluated at tier \(tier.rawValue) (\(arms) not run, EX-1)"
        let groups: [(String, [RuleID])] = [
            ("new rows", [.n01, .n1i, .n02, .n03, .n06, .n07]),
            ("modified rows", [.m01, .m02, .m2s, .m03, .m04, .m05, .m06, .m07, .m08, .m10, .m11]),
            (
                "support-affected rows",
                [.s01, .s02, .s03, .s04, .s05, .s06, .u01, .u02, .u03, .u04, .u05, .u06, .u08, .u09, .u10]
            ),
            // X5's R00 alternative reads R00 alone and X6 reads no cell, so both still fire below tier 2.
            ("dropped and silenced rows", [.x01, .x1r, .x02, .x03, .x04]),
        ]
        return groups.compactMap { scope, rules in
            let unread = rules.filter { rule in
                tier == .one ? !unaffectedAtTierOne.contains(rule) : true
            }
            return unread.isEmpty ? nil : DisabledRule(rules: unread, scope: scope, reason: reason)
        }
    }

    /// At tier 1 (R10 missing), the rules that read only R01 and R11 still run.
    static let unaffectedAtTierOne: Set<RuleID> = [.n01, .n1i, .n02, .n03, .n06, .n07]
}
