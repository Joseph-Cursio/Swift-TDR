/// TQ-1 (E49): buckets each new or modified row by its most severe matched bucketed rule, and
/// counts dropped and silenced rows by the X-rule each matched.
public enum TestQualityCounter {
    /// TQ-1: the test-quality block for `rows`, every bucket in TQ-1's order.
    public static func block(_ rows: [MatrixRow]) -> TestQualityBlock {
        let population = rows.filter(CrossRowAnalysis.isNewOrModified)
        var members: [TestQualityBucket: [MatrixRow]] = [:]
        var reasons: [TestQualityBucket: Set<String>] = [:]
        for row in population {
            if let (rule, bucket) = bucketed(row) {
                members[bucket, default: []].append(row)
                reasons[bucket, default: []].insert(rule.rawValue)
            } else {
                members[.indeterminate, default: []].append(row)
                let primary = row.verdict?.primary ?? .gate
                reasons[.indeterminate, default: []].insert(primary == .gate ? "gated" : primary.rawValue)
            }
        }
        let buckets = TestQualityBucket.allCases.map { bucket in
            let bucketRows = members[bucket] ?? []
            let randomised = bucket == .passOnBoth ? bucketRows.filter(\.facts.isRandomised) : []
            return TestQualityBucketCount(
                bucket: bucket, count: bucketRows.count, rules: ordered(reasons[bucket] ?? [], bucket: bucket),
                randomised: randomised.count, trialBudgets: budgets(randomised)
            )
        }
        return TestQualityBlock(population: population.count, buckets: buckets, removed: removed(rows))
    }

    /// TQ-1: the row's most severe matched bucketed rule and its bucket; `nil` when none matched.
    static func bucketed(_ row: MatrixRow) -> (rule: RuleID, bucket: TestQualityBucket)? {
        // CF-2 (E60): a known-flaky row's change of outcome is not evidence, so its replaced
        // finding buckets nothing and the row counts as Indeterminate.
        guard row.verdict?.primary != .knownFlaky else {
            return nil
        }
        return (row.verdict?.findings ?? [])
            .compactMap { finding in bucket(of: finding.rule).map { (finding, $0) } }
            .min { Finding.precedes($0.0, $1.0) }
            .map { ($0.0.rule, $0.1) }
    }

    /// The bucket of `rule`, from TQ-1's lists.
    static func bucket(of rule: RuleID) -> TestQualityBucket? {
        TestQualityBucket.allCases.first { $0.rules.contains(rule) }
    }

    /// Rules in TQ-1's list order, then other reasons sorted.
    static func ordered(_ reasons: Set<String>, bucket: TestQualityBucket) -> [String] {
        let listed = bucket.rules.map(\.rawValue).filter(reasons.contains)
        return listed + reasons.subtracting(listed).sorted()
    }

    static func budgets(_ rows: [MatrixRow]) -> [Int?] {
        let all = rows.flatMap(\.facts.trialBudgets)
        let known = Array(Set(all.compactMap(\.self))).sorted().map(Optional.some)
        return known + (all.contains { $0 == nil } || (all.isEmpty && !rows.isEmpty) ? [nil] : [])
    }

    static func removed(_ rows: [MatrixRow]) -> RemovedGuarantees {
        let removedRows = rows.filter { [.dropped, .silenced].contains($0.changeClass) }
        let xRules: Set<RuleID> = [.x01, .x1r, .x02, .x03, .x04, .x05, .x06]
        var rules: Set<RuleID> = []
        var indeterminate = 0
        for row in removedRows {
            let matched = (row.verdict?.findings ?? []).filter { xRules.contains($0.rule) }.min(by: Finding.precedes)
            if let matched {
                rules.insert(matched.rule)
            } else {
                indeterminate += 1
            }
        }
        return RemovedGuarantees(count: removedRows.count, rules: rules.sorted(), indeterminate: indeterminate)
    }
}
