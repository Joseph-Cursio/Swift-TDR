/// FI-1, FI-2, FI-3 (E36): evaluates every rule of a row's class against its cells.
///
/// A constraint matches, mismatches or stops. In one alternative a failed fact, then a mismatch,
/// beats a stop. A D or declared cell that a matched rule names reads as a mismatch for the
/// other rules ("clearing"). Rules whose requirements the row does not meet are removed
/// before evaluation: they neither match nor stop (NO-4). A matched rule that yields to another matched one
/// is dropped (U2 and S3 to S5, E133). Where the other one is only stopped, the yielding rule stands alone: the cell
/// that stopped the other is not a reason to call the row Indeterminate.
public enum RowEvaluator {
    /// FI-1, FI-2: the rules of `rules` the row matches, and those its cells stop.
    public static func evaluate(_ rules: [ResolvedRule], context: RowContext) -> RowEvaluation {
        let enabled = rules.compactMap { enable($0, context: context) }
        var results = enabled.map { rule in (rule, result(rule, context: context, named: [])) }
        let named = namedArms(results.map(\.1), context: context)
        if !named.isEmpty {
            results = results.map { rule, current in
                guard case .stopped = current else {
                    return (rule, current)
                }
                return (rule, result(rule, context: context, named: named))
            }
        }
        var matched: [MatchedRule] = []
        var stopped: [StoppedRuleResult] = []
        for (rule, outcome) in results {
            let level = context.cross.level(of: rule.spec)
            switch outcome {
            case .matched(let alternative):
                matched.append(MatchedRule(rule: rule, alternative: alternative, level: level))

            case .stopped(let cells):
                stopped.append(StoppedRuleResult(rule: rule, cells: cells, level: level))

            case .notMatched:
                break
            }
        }
        let matchedRules = Set(matched.map(\.rule.id))
        let yielding = matched.compactMap(\.rule.spec.yieldsTo) + stopped.compactMap(\.rule.spec.yieldsTo)
        matched.removeAll { $0.rule.spec.yieldsTo.map(matchedRules.contains) ?? false }
        stopped.removeAll { yielding.contains($0.rule.id) }
        return RowEvaluation(matched: matched, stopped: stopped)
    }

    /// `rule` with only the alternatives the row can evaluate; `nil` when none is left.
    static func enable(_ rule: ResolvedRule, context: RowContext) -> ResolvedRule? {
        let alternatives = rule.alternatives.filter { alternative in
            guard Set(alternative.requires).isSubset(of: context.satisfied) else {
                return false
            }
            return !context.baseBroken || alternative.arms.allSatisfy { $0.production == .head }
        }
        guard !alternatives.isEmpty else {
            return nil
        }
        var enabled = rule
        enabled.alternatives = alternatives
        return enabled
    }

    /// Matched if any alternative matched; else stopped if any stopped; else not matched.
    static func result(_ rule: ResolvedRule, context: RowContext, named: Set<Arm>) -> RuleResult {
        var stops: [StopCell] = []
        for alternative in rule.alternatives {
            switch evaluate(alternative, rule: rule.spec, context: context, named: named) {
            case .matched(let matched):
                return .matched(matched)

            case .stopped(let cells):
                stops += cells

            case .notMatched:
                continue
            }
        }
        return stops.isEmpty ? .notMatched : .stopped(stops)
    }

    static func evaluate(
        _ alternative: ResolvedAlternative, rule: RuleSpec, context: RowContext, named: Set<Arm>
    ) -> RuleResult {
        guard factsHold(rule.facts, context: context) else {
            return .notMatched
        }
        var stops: [StopCell] = []
        for constraint in alternative.constraints {
            let view = context.view(constraint.arm)
            let status = CellStatus.of(constraint.predicate, view, arm: constraint.arm, named: named, rule: rule)
            switch status {
            case .match:
                continue

            case .mismatch:
                return .notMatched

            case .stop(let cell):
                stops.append(cell)
            }
        }
        guard stops.isEmpty else {
            return .stopped(stops)
        }
        let related = alternative.relations.allSatisfy { relation in
            guard let lhs = context.view(relation.lhs).redKind, let rhs = context.view(relation.rhs).redKind else {
                return false
            }
            return (lhs == rhs) == (relation.kind == .same)
        }
        return related ? .matched(alternative) : .notMatched
    }

    static func factsHold(_ facts: [FactConstraint], context: RowContext) -> Bool {
        facts.allSatisfy { fact in
            switch fact {
            case .edit(let kinds):
                context.editKind.map(kinds.contains) ?? false

            case .replacement(let wanted):
                (context.cross.replacement != nil) == wanted

            case .targetIsRemoved(let wanted):
                context.cross.targetIsRemoved == wanted

            case .knownIssuePasses:
                context.views.values.contains(.xfail(.pass))
            }
        }
    }

    /// The arms whose D or declared value some matched rule names.
    static func namedArms(_ results: [RuleResult], context: RowContext) -> Set<Arm> {
        var named: Set<Arm> = []
        for case .matched(let alternative) in results {
            for constraint in alternative.constraints {
                switch context.view(constraint.arm) {
                case .dncUnit where constraint.predicate.namesD,
                     .skipped where constraint.predicate == .skipped,
                     .xfail where constraint.predicate.namesKnownIssue:
                    named.insert(constraint.arm)

                default:
                    continue
                }
            }
        }
        return named
    }
}
