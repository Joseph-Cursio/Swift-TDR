/// §7.6 and §7.7: evaluates every row (FI-1, FI-2), in two passes for the cross-row rules
/// (E46), then the run-level rules, NZ-1's groups, the headline and TQ-1.
public struct FindingsEngine: Sendable {
    public var table: RuleTable
    public var context: FindingsContext

    public init(table: RuleTable, context: FindingsContext) {
        self.table = table
        self.context = context
    }

    public func evaluate(_ rows: [MatrixRow]) -> FindingsOutcome {
        let classified = ClassifierContradiction.apply(rows)
        let judge = RowJudge(table: table, context: context)
        let firstPass = classified.map { judge.evaluation($0, cross: .empty) }
        let cross = CrossRowAnalysis.facts(rows: classified, firstPass: firstPass, context: context)
        var judged = zip(classified, cross).map { row, facts in
            var verdicted = row
            verdicted.verdict = judge.verdict(row, cross: facts)
            return verdicted
        }
        let knownFlaky = KnownFlaky(listed: context.knownFlaky).apply(to: &judged)
        let groups = FindingClusterer.groups(judged, table: table)
        judged = FindingClusterer.assign(groups, to: judged)
        let headline = FindingsHeadline(judged, baseBroken: context.baseBroken != nil) { framework in
            !context.flags(for: framework).reportsSkipped
        }
        var report = FindingsReport(
            headline: headline,
            testQuality: TestQualityCounter.block(judged),
            groups: groups,
            runFindings: RunRuleEvaluator.findings(rows: judged, table: table, context: context),
            disabled: DisabledRules.list(rows: judged, context: context)
        )
        report.removedTargetRows = judged.count { row in
            guard [.dropped, .silenced].contains(row.changeClass), case .harnessIncompatible = row.outcome(.r10) else {
                return false
            }
            return true
        }
        report.lead = LeadOrder(rows: judged, baseBroken: context.baseBroken != nil)
        report.knownFlaky = knownFlaky
        report.tableFingerprint = String(ContentHash.sha256(RuleCatalogue.text(table)).prefix(12))
        return FindingsOutcome(rows: judged, report: report)
    }
}
