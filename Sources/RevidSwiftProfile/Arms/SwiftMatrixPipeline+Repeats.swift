import RevidCore

/// EX-5 phase 2: the requested cells rerun alone in fresh processes, grouped by workspace state.
extension SwiftMatrixPipeline {
    /// One cell to repeat: its row, the test's key in the arm's tree and how to select it.
    struct RepeatTarget {
        var row: TestKey
        var key: TestKey
        var test: PendingTest
    }

    static func repeatCells(_ rows: [MatrixRow], requests: [RepeatRequest], context: inout ArmContext) -> [MatrixRow] {
        let repeats = collectRepeats(rows, requests: requests, context: &context)
        let tier = context.request.tier
        return rows.map { row in
            let requested = repeats.filter { $0.value[row.key] != nil }
            guard !requested.isEmpty else {
                return row
            }
            var updated = row
            updated.cells = row.cells.map { armCell in
                guard let runs = requested[armCell.arm]?[row.key] else {
                    return armCell
                }
                var combined = armCell
                combined.cell = RepetitionProtocol.combine(armCell.cell, repeats: runs)
                return combined
            }
            updated.repeated = true
            updated.changesOutcome = MatrixBuilder.changesOutcome(updated, tier: tier)
            return updated
        }
    }

    /// The repeats' cells per arm and row.
    static func collectRepeats(
        _ rows: [MatrixRow], requests: [RepeatRequest], context: inout ArmContext
    ) -> [Arm: [TestKey: [CellResult]]] {
        let settings = context.request.settings
        var repeats: [Arm: [TestKey: [CellResult]]] = [:]
        for arm in repeatOrder(context) {
            let wanted = requests.filter { $0.arms.contains(arm) }
            let times = (arm.isHybrid ? settings.hybridRepetitions : settings.repetitions) - 1
            guard !wanted.isEmpty, times > 0, var workspace = context.workspaces[arm.production],
                  var runner = context.runners[arm], let result = context.results[arm] else {
                continue
            }
            let ready = timedSwap(&workspace, to: arm, context: &context)
            context.workspaces[arm.production] = workspace
            guard ready else {
                context.disclosures.append("\(arm.rawValue)'s workspace did not rebuild as before, so its cells "
                    + "were not repeated (EX-5)")
                continue
            }
            let targets = repeatTargets(wanted, rows: rows, arm: arm, result: result)
            let runs = runner.repeated(targets.map(\.test), times: times)
            let keychain = runner.takeKeychainWarning()
            if !keychain.isEmpty {
                context.results[arm]?.warnings = (result.warnings + keychain.map { "repeats: \($0)" }).sorted()
            }
            context.bookTests(arm, runner: &runner)
            context.runners[arm] = runner
            for target in targets {
                repeats[arm, default: [:]][target.row] = runs.compactMap { run in
                    MatrixBuilder.reading(for: target.key, in: run)?.cell
                }
            }
        }
        return repeats
    }

    /// The tests to repeat in `arm`, selected from the run its row's cell came from.
    static func repeatTargets(
        _ requests: [RepeatRequest], rows: [MatrixRow], arm: Arm, result: ArmResult
    ) -> [RepeatTarget] {
        requests.compactMap { request in
            guard let row = rows.first(where: { $0.key == request.row }), let key = row.key(in: arm) else {
                return nil
            }
            let selected = row.cells.first { $0.arm == arm }?.run == .selection
            let reading = MatrixBuilder.reading(for: key, in: selected ? result.selectionTests : result.tests)
            return reading.map { RepeatTarget(row: request.row, key: key, test: PendingTest($0)) }
        }
    }

    /// Per workspace, the arm whose test tree is on disk first, so each workspace swaps at most
    /// once more.
    static func repeatOrder(_ context: ArmContext) -> [Arm] {
        [Revision.base, .head].flatMap { revision -> [Arm] in
            let arms = context.request.tier.arms.filter { $0.production == revision }
            let current = context.workspaces[revision]?.testsOnDisk
            return arms.filter { $0.tests == current } + arms.filter { $0.tests != current }
        }
    }
}
