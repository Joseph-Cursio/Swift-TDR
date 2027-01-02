/// A complete plain-text catalogue of a rule table: what RP-1's fingerprint hashes. Two tables
/// that judge any row differently differ here (patterns, alternatives, requirements, facts,
/// levels, texts, buckets and group cells).
public enum RuleCatalogue {
    /// RP-1: one block per rule, in table order, then each class's resolved alternatives.
    public static func text(_ table: RuleTable) -> String {
        var lines: [String] = []
        for spec in table.specs {
            let escalation = spec.escalations.map { " → \($0.level.rawValue) if \($0.condition.rawValue)" }.joined()
            let pending = spec.pendingInCommitReview
            lines.append("\(spec.id.rawValue)|\(spec.level.rawValue)\(escalation)|pending:\(pending)")
            lines.append("  text|\(spec.text.all.joined(separator: "|"))|detail:\(spec.titleDetail)")
            lines.append("  scope|\(RuleDocument.scope(spec.scope))|bucket:\(spec.bucket?.rawValue ?? "-")")
            lines.append("  requires|" + spec.requires.map(\.rawValue).joined(separator: ","))
            lines.append("  facts|" + spec.facts.map(factText).joined(separator: ","))
            lines.append("  known-issue-as-pass|\(spec.knownIssueAsPass)")
            lines.append("  yields-to|\(spec.yieldsTo?.rawValue ?? "-")")
            for changeClass in spec.scope.classes {
                let resolved = ResolvedRule.resolve(spec, for: changeClass)
                lines.append("  \(changeClass.rawValue)|group:\(resolved.groupArm?.rawValue ?? "-")")
                lines += resolved.alternatives.map { "    " + alternativeText($0) }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func alternativeText(_ alternative: ResolvedAlternative) -> String {
        let cells = alternative.constraints.map { "\($0.arm.rawValue)=\($0.predicate.rawValue)" }
        let relations = alternative.relations.map { "\($0.lhs.rawValue)~\($0.rhs.rawValue):\($0.kind.rawValue)" }
        return (cells + relations).joined(separator: " ") + " requires:" + alternative.requires.map(\.rawValue)
            .joined(separator: ",")
    }

    static func factText(_ fact: FactConstraint) -> String {
        switch fact {
        case .replacement(let wanted):
            return "replacement=\(wanted)"

        case .targetIsRemoved(let wanted):
            return "target-removed=\(wanted)"

        case .knownIssuePasses:
            return "known-issue-passes"

        case .edit(let kinds):
            let names = kinds.map { kind -> String in
                switch kind {
                case .structural: "structural"
                case .input: "input"
                case .assertive(let direction): "assertive(\(direction.rawValue))"
                }
            }
            return "edit=" + names.sorted().joined(separator: "/")
        }
    }
}
