import TDReviewCore

/// EX-5 phase 2: the requested cells rerun alone in fresh processes, grouped by workspace state.
extension SwiftMatrixPipeline {
    /// One cell to repeat: its row and how to select its test.
    struct RepeatTarget {
        var row: RowIdentity
        var test: PendingTest
    }

    static func repeatCells(_ rows: [MatrixRow], requests: [RepeatRequest], context: inout ArmContext) -> [MatrixRow] {
        let repeats = collectRepeats(rows, requests: requests, context: &context)
        return joined(rows, repeats: repeats, settings: context.request.settings, tier: context.request.tier)
    }

    /// `rows` with the later runs of the cells in `repeats`. A run that gave no result isn't among them.
    static func joined(
        _ rows: [MatrixRow], repeats: [Arm: [RowIdentity: [CellResult]]], settings: ArmSettings, tier: Tier
    ) -> [MatrixRow] {
        rows.map { row in
            let requested = repeats.filter { $0.value[row.identity] != nil }
            guard !requested.isEmpty else {
                return row
            }
            var updated = row
            updated.cells = row.cells.map { armCell in
                guard let runs = requested[armCell.arm]?[row.identity] else {
                    return armCell
                }
                return armCell.joined(with: runs, asked: settings.laterRuns(of: armCell.arm))
            }
            updated.repeated = true
            updated.changesOutcome = MatrixBuilder.changesOutcome(updated, tier: tier)
            return updated
        }
    }

    /// The repeats' cells per arm and row.
    static func collectRepeats(
        _ rows: [MatrixRow], requests: [RepeatRequest], context: inout ArmContext
    ) -> [Arm: [RowIdentity: [CellResult]]] {
        let settings = context.request.settings
        var repeats: [Arm: [RowIdentity: [CellResult]]] = [:]
        for arm in repeatOrder(context) {
            let wanted = requests.filter { $0.arms.contains(arm) }
            let times = settings.laterRuns(of: arm)
            guard !wanted.isEmpty, times > 0, var workspace = context.workspaces[arm.production],
                  var runner = context.runners[arm], let result = context.results[arm] else {
                continue
            }
            let ready = swapBack(&workspace, to: arm, context: &context)
            context.workspaces[arm.production] = workspace
            guard ready else {
                context.disclosures.append("\(arm.rawValue)'s workspace did not rebuild as before, so its cells "
                    + "were not repeated (EX-5)")
                continue
            }
            let targets = repeatTargets(wanted, rows: rows, arm: arm, result: result)
            context.request.onStep?(.repeating(arm, tests: targets.count))
            let runs = runner.repeated(targets.map(\.test), times: times)
            let keychain = runner.takeKeychainWarning()
            if !keychain.isEmpty {
                context.results[arm]?.warnings = (result.warnings + keychain.map { "repeats: \($0)" }).sorted()
            }
            context.bookTests(arm, runner: &runner)
            context.runners[arm] = runner
            repeats[arm] = repeatedCells(targets, runs: runs)
        }
        return repeats
    }

    /// Each target's cells in `runs`, which hold one result per target in the targets' order. A lookup by key
    /// would miss the namesakes whose cells the arm's own run placed (E119).
    static func repeatedCells(_ targets: [RepeatTarget], runs: [[TestRunResult]]) -> [RowIdentity: [CellResult]] {
        let cells = targets.indices.map { index in runs.compactMap { $0[index].cell } }
        return Dictionary(zip(targets.map(\.row), cells)) { first, _ in first }
    }

    /// The tests to repeat in `arm`, selected from the run its row's cell came from.
    static func repeatTargets(
        _ requests: [RepeatRequest], rows: [MatrixRow], arm: Arm, result: ArmResult
    ) -> [RepeatTarget] {
        requests.compactMap { request in
            guard let row = rows.first(where: { $0.identity == request.row }),
                  let test = row.declaration(in: arm) else {
                return nil
            }
            let selected = row.cells.first { $0.arm == arm }?.run == .selection
            let reading = MatrixBuilder.reading(for: test, in: selected ? result.selectionTests : result.tests)
            return reading.map { reading in
                var pending = PendingTest(reading)
                if test.twins > 1, !SwiftTestFilter.hasSourceLocation(pending.runnerID) {
                    // Its filter runs its twins too, so its own result is the one on its lines (E119).
                    pending.span = test.span
                }
                return RepeatTarget(row: request.row, test: pending)
            }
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

extension ArmSettings {
    /// EX-5: how often a repeated cell of `arm` is run after its first run.
    func laterRuns(of arm: Arm) -> Int {
        (arm.isHybrid ? hybridRepetitions : repetitions) - 1
    }
}
