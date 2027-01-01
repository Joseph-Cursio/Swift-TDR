/// Gathers FI-5's results and checks each combination (E50).
struct EnumerationCollector: Sendable {
    let table: RuleTable
    var evaluations = 0
    var z1Tuples: [String] = []
    /// Unnamed families: class and stopping arms → tuple count, and the values seen per arm.
    var unnamedTuples: [UnnamedKey: Int] = [:]
    var unnamedValues: [UnnamedKey: [Arm: Set<String>]] = [:]
    var coFiring: Set<RulePair> = []
    var violations: [String] = []

    init(table: RuleTable) {
        self.table = table
    }

    var report: EnumerationReport {
        EnumerationReport(
            evaluations: evaluations, z1Tuples: z1Tuples.sorted(), unnamed: families, coFiring: coFiring.sorted(),
            violations: Array(violations.prefix(50))
        )
    }

    /// Adds `other`'s results after this collector's.
    mutating func merge(_ other: Self) {
        evaluations += other.evaluations
        z1Tuples += other.z1Tuples
        coFiring.formUnion(other.coFiring)
        violations += other.violations
        unnamedTuples.merge(other.unnamedTuples, uniquingKeysWith: +)
        unnamedValues.merge(other.unnamedValues) { mine, theirs in
            mine.merging(theirs) { $0.union($1) }
        }
    }

    var families: [UnnamedFamily] {
        let unsorted = unnamedTuples.map { key, tuples in
            let values = unnamedValues[key] ?? [:]
            let armTexts = key.arms.map { arm in
                "\(arm.rawValue) " + (values[arm] ?? []).sorted().joined(separator: "/")
            }
            return UnnamedFamily(changeClass: key.changeClass, cells: armTexts.joined(separator: " · "), tuples: tuples)
        }
        return unsorted.sorted()
    }

    mutating func record(
        _ verdict: RowVerdict, row: MatrixRow, setting: EnumerationSetting, tuple: [Arm: Outcome], reference: Bool
    ) {
        evaluations += 1
        let recorded = verdict.findings.map(\.rule)
        let rules = recorded.filter { !$0.isGateType }
        if verdict.primary == .z01 {
            z1Tuples.append(setting.describe(tuple))
        }
        for (index, first) in rules.enumerated() {
            for second in rules.dropFirst(index + 1) {
                coFiring.insert(RulePair(first, second))
            }
        }
        for problem in problems(verdict, row: row, setting: setting, rules: rules) {
            violations.append("\(problem): \(setting.describe(tuple))")
        }
        if reference, setting.isReference, verdict.primary == .gate {
            recordUnnamed(verdict, changeClass: row.changeClass)
        }
    }

    func problems(_ verdict: RowVerdict, row: MatrixRow, setting: EnumerationSetting, rules: [RuleID]) -> [String] {
        var found: [String] = []
        let readSet = ClassReads.readSet(row.changeClass)
        let gateOutsideReadSet = verdict.findings.contains { finding in
            finding.rule == .gate && !finding.evidence.allSatisfy { readSet.contains($0.arm) }
        }
        if gateOutsideReadSet {
            found.append("a gate reason names a cell the class does not read")
        }
        if verdict.countsInK, verdict.level == .neutral {
            found.append("a row counted in k reads neutral")
        }
        if RuleTableValidator.discriminators.contains(verdict.primary), !row.changesOutcome {
            found.append("a discriminating primary without a change of outcome")
        }
        if setting.newKnownIssue, setting.profile.flags.reportsExpectedFailure, row.knownIssuePasses,
           ![.mostSuspicious, .suspicious, .verify, .indeterminate].contains(verdict.level) {
            found.append("a known issue on the new code only reads \(verdict.level.rawValue)")
        }
        if setting.baseBroken {
            if !verdict.has(.b01) { found.append("B1 missing under a broken base") }
            if let transition = rules.first(where: { !readsHeadOnly($0, row.changeClass) }) {
                found.append("\(transition.rawValue) matched under B1")
            }
        }
        found += disabledMatches(rules, setting: setting)
        for partition in RuleEnumeration.partitions where rules.count(where: partition.contains) > 1 {
            found.append("rules of one partition co-fire: \(rules.filter(partition.contains).map(\.rawValue))")
        }
        return found
    }

    func disabledMatches(_ rules: [RuleID], setting: EnumerationSetting) -> [String] {
        var disabled: Set<RuleID> = []
        if setting.profile.framework == "lossy" { disabled.formUnion([.u06, .u07, .u09, .u10, .n05, .n06, .n07, .x05]) }
        if setting.profile.framework == "no-site" { disabled.formUnion([.n01, .n06]) }
        if setting.randomised { disabled.formUnion([.s04, .s05]) }
        return rules.filter(disabled.contains).map { "\($0.rawValue) matched while disabled" }
    }

    /// Whether some alternative of `rule` reads new-code cells only (it survives B1).
    func readsHeadOnly(_ rule: RuleID, _ changeClass: ChangeClass) -> Bool {
        guard let resolved = table.resolved(for: changeClass).first(where: { $0.id == rule }) else {
            return true
        }
        return resolved.alternatives.contains { $0.arms.allSatisfy { $0.production == .head } }
    }

    mutating func recordUnnamed(_ verdict: RowVerdict, changeClass: ChangeClass) {
        guard let gate = verdict.findings.first(where: { $0.rule == .gate }) else {
            return
        }
        let suffixes = ["DNC(unit)", "SKIPPED", "XFAIL"]
        let texts = gate.evidence.map(\.outcome)
        guard texts.allSatisfy({ text in suffixes.contains { text.hasSuffix($0) } }) else {
            return
        }
        var values: [Arm: Set<String>] = [:]
        for cell in gate.evidence {
            values[cell.arm, default: []].insert(String(cell.outcome.dropFirst(cell.arm.rawValue.count + 1)))
        }
        let key = UnnamedKey(changeClass: changeClass, arms: values.keys.sorted())
        unnamedTuples[key, default: 0] += 1
        unnamedValues[key] = (unnamedValues[key] ?? [:]).merging(values) { $0.union($1) }
    }
}
