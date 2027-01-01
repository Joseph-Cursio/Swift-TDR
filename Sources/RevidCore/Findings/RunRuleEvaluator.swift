/// E47: the run-level rules C2, C3, C4 (static arm) and CR1.
public enum RunRuleEvaluator {
    /// E47: the run-level findings in rule order: C2, C3, C4, then CR1 per crashed arm (per run's record, E101).
    public static func findings(rows: [MatrixRow], table: RuleTable, context: FindingsContext) -> [RunFinding] {
        var found: [RunFinding] = []
        let diff = context.productionDiff
        let outside = OutsideChanges(context.outsidePaths)
        if diff.testOnly, context.baseBroken == nil, let spec = table.spec(.c02) {
            // CF-2 (E60): a listed test's change of outcome is a note, never a run-level finding.
            let listed = KnownFlaky(listed: context.knownFlaky)
            let moved = rows.filter { diagonalMoved($0) && !listed.contains($0) }.map(\.key)
            if !moved.isEmpty {
                found.append(outside.limited(RunFinding(
                    spec: spec, evidence: "\(moved.count) test(s) read differently in R00 and R11", members: moved
                )))
            }
        }
        if diff.testOnly, let spec = table.spec(.c03) {
            found.append(outside.limited(RunFinding(spec: spec, evidence: diff.uncountedNote)))
        }
        if let spec = table.spec(.c04), let blast = blastRadius(rows: rows, context: context) {
            found.append(outside.limited(RunFinding(
                spec: spec, evidence: "\(blast.count) changed outcomes in test targets that reach no touched module",
                members: blast
            )))
        }
        if let spec = table.spec(.cr1) {
            // E101: one finding per arm, one phrase per run's record; members are every record's suspects.
            for arm in context.arms where !arm.unreproducedCrashes.isEmpty {
                let records = arm.unreproducedCrashes
                found.append(RunFinding(
                    spec: spec,
                    evidence: records.map { crashEvidence($0, arm: arm.arm) }.joined(separator: "; "),
                    members: members(Set(records.flatMap(\.suspects)), rows: rows, arm: arm.arm)
                ))
            }
        }
        return found
    }

    /// The keys of the suspects' rows, with ID-3's tie-breaker where the row has one (E119); a suspect's own
    /// key when no row or more than one can be its. One per row: two runs can place a test on different lines,
    /// the runner's (`@Test`'s) and the inventory's (the first attribute's).
    private static func members(_ suspects: Set<PlacedTest>, rows: [MatrixRow], arm: Arm) -> [TestKey] {
        let named = Dictionary(grouping: rows) { $0.key(in: arm)?.withoutTieBreaker }
        var found = Set<RowIdentity>()
        var unknown = Set<PlacedTest>()
        for suspect in suspects {
            let own = (named[suspect.key.withoutTieBreaker] ?? []).filter { row in
                row.declaration(in: arm).map(suspect.isDeclared) ?? false
            }
            if own.count == 1 {
                found.insert(own[0].identity)
            } else {
                unknown.insert(PlacedTest(key: suspect.key, file: suspect.file))
            }
        }
        return found.map(\.key) + unknown.map(\.key)
    }

    /// CR1's phrase for one run's record (E101): `R11: a test process crashed; 3 tests running in it
    /// were rerun alone, none crashed`, with `R11 (rerunning R01's selection)` for a selection run.
    static func crashEvidence(_ record: UnreproducedCrash, arm: Arm) -> String {
        let label = record.rerunFor.map { "\(arm.rawValue) (rerunning \($0.rawValue)'s selection)" } ?? arm.rawValue
        let crashed = record.processes == 1 ? "a test process crashed" : "\(record.processes) test processes crashed"
        let pronoun = record.processes == 1 ? "it" : "them"
        let running = record.suspects.count
        let alone = record.rerunAlone.count
        if running == 0 {
            return "\(label): \(crashed) with no test running"
        }
        if alone == running {
            return "\(label): \(crashed); \(running) tests running in \(pronoun) were rerun alone, none crashed"
        }
        return "\(label): \(crashed); \(running) tests running in \(pronoun) were rerun alone or in smaller groups "
            + "(\(alone) alone), none crashed alone"
    }

    /// C2: a row in both trees whose R00 and R11 cells are determinate and read differently.
    static func diagonalMoved(_ row: MatrixRow) -> Bool {
        guard row.baseKey != nil, row.headKey != nil else {
            return false
        }
        guard let old = row.comparedSymbol(.r00), let new = row.comparedSymbol(.r11),
              !RowJudge.selectionDependent(row, .r00), !RowJudge.selectionDependent(row, .r11) else {
            return false
        }
        return old != new
    }

    /// C4 (static arm): the k rows whose test target reaches no touched production module,
    /// when there are more than the threshold. `nil` when the rule cannot be evaluated.
    static func blastRadius(rows: [MatrixRow], context: FindingsContext) -> [TestKey]? {
        guard let reach = context.linkage.moduleReach else {
            return nil
        }
        let touched = Set(context.linkage.hunks.compactMap(\.module))
        guard !touched.isEmpty else {
            return nil
        }
        let outside = rows.filter { row in
            guard row.verdict?.countsInK == true, let modules = reach.modules(reachedBy: row.key.module) else {
                return false
            }
            return touched.isDisjoint(with: modules)
        }
        return outside.count > context.blastRadiusThreshold ? outside.map(\.key) : nil
    }
}
