import Foundation
import TDReviewCore

/// SW-8, SW-9, EX-2, EX-3, EX-6: the hybrid arms, swapped into the pure arms' workspaces.
extension SwiftMatrixPipeline {
    /// Tier 1 and 2: R01 in the base workspace, R10 in the head workspace, each compared with
    /// its pure partner run on the same selection.
    static func runHybrids(_ rows: [MatrixRow], context: inout ArmContext) {
        let tier = context.request.tier
        let hybrids = tier.arms.filter(\.isHybrid)
        guard !hybrids.isEmpty else {
            return
        }
        let builder = MatrixBuilder(tier: .zero, arms: Array(context.results.values))
        if let broken = builder.baseBroken(rows) {
            for hybrid in hybrids {
                let detail = "base broken (EX-13): \(broken)"
                context.results[hybrid] = ArmResult(arm: hybrid, status: .notRun, statusDetail: detail)
            }
            return
        }
        let drift = ManifestDrift(base: context.analysis.base.package, head: context.analysis.head.package)
        if let detail = drift.packageLevelDetail {
            for hybrid in hybrids {
                context.results[hybrid] = ArmResult(arm: hybrid, status: .harnessIncompatible, statusDetail: detail)
            }
            return
        }
        var swapped: [Arm] = []
        for hybrid in hybrids {
            enter(hybrid, rows: rows, gated: drift.gated, context: &context)
            if context.workspaces[hybrid.production]?.states[hybrid.tests] != nil {
                swapped.append(hybrid)
            }
            if let partner = ComparisonPairs.partner(of: hybrid) {
                runPartnerSelection(partner, for: hybrid, context: &context)
            }
        }
        context.disclosures += manifestDisclosures(drift, swapped: swapped)
    }

    /// E86, E91, E92: the drift's header lines: E86's line only when the targets were not read
    /// (the layout's convention line is in the header then), never beside "targets read from …
    /// without running it", and only when some hybrid in `swapped` had its test tree swapped in
    /// (a hybrid E88 skipped, or one whose overlay could not be applied, swapped nothing).
    static func manifestDisclosures(_ drift: ManifestDrift, swapped: [Arm]) -> [String] {
        drift.unreadButUnchanged && !swapped.isEmpty ? [unchangedManifestDisclosure(swapped: swapped)] : []
    }

    /// E86: the header line when a manifest that is not static is the same at both revisions,
    /// naming the hybrids that swapped (E92).
    static func unchangedManifestDisclosure(swapped: [Arm]) -> String {
        let subject = swapped.count > 1 ? "the hybrids swap" : swapped.map(\.rawValue).joined() + " swaps"
        return "the manifest is not static but is the same at both revisions, so no target declaration differs "
            + "(SW-9); \(subject) the test roots found by SwiftPM convention, and test-support targets outside "
            + "Tests/ stay at the production revision unless .td-review.yml declares them (D19)"
    }

    /// E86's line when both hybrids swapped.
    static let unchangedManifestDisclosure = unchangedManifestDisclosure(swapped: [.r01, .r10])

    /// Swaps `hybrid`'s test tree into its production workspace, repairs and runs its selection.
    static func enter(_ hybrid: Arm, rows: [MatrixRow], gated: [String: String], context: inout ArmContext) {
        let production = hybrid.production
        guard let pure = context.results[Arm(production: production, tests: production)],
              var workspace = context.workspaces[production] else {
            return
        }
        guard pure.status == .ran else {
            context.results[hybrid] = blocked(hybrid, by: pure)
            return
        }
        let testSide = context.analysis.side(hybrid.tests)
        let plan = OverlayPlan(
            production: context.analysis.side(production).package, tests: testSide.package, gated: gated
        )
        context.plans[hybrid] = plan
        guard !skipSwap(hybrid, rows: rows, packageRoot: workspace.packageRoot, context: &context) else { return }
        guard enterOverlay(hybrid, plan: plan, workspace: &workspace, context: &context) else {
            context.workspaces[production] = workspace
            context.results[hybrid] = overlayFailed(hybrid, plan: plan)
            return
        }
        let scope = RepairScope(testSide, only: Set(plan.swappedTargets))
        let state = context.repair(hybrid, scope, workspace: &workspace)
        workspace.states[hybrid.tests] = state
        context.workspaces[production] = workspace
        var runner = runner(for: hybrid, packageRoot: workspace.packageRoot, context: context)
        let fingerprint = runner.fingerprint()
        if let failure = state.failure {
            context.results[hybrid] = ArmResult(
                arm: hybrid, status: .harnessIncompatible, statusDetail: "\(failure) in this workspace (EX-3)",
                fingerprint: fingerprint, buildDiagnostics: state.failureDiagnostics, repair: state.report,
                overlay: plan.summary
            )
            return
        }
        let preassigned = gatedCells(testSide, plan: plan) + repairCells(testSide, state: state)
        context.preassigned[hybrid] = preassigned
        let selection = selection(for: hybrid, rows: rows, context: context)
        context.selections[hybrid] = selection
        let phase = selection.keys.isEmpty
            ? ChannelPhase() : runner.run(selection: selection, preassigned: preassigned)
        let warnings = phase.warnings + runner.takeKeychainWarning()
        context.bookTests(hybrid, runner: &runner)
        context.runners[hybrid] = runner
        context.results[hybrid] = ArmResult(
            arm: hybrid, status: .ran, tests: phase.tests + preassigned, channels: runner.channels,
            fingerprint: fingerprint, isolatedReruns: phase.reruns,
            unreproducedCrashes: phase.unreproducedCrash.map { [$0] } ?? [],
            warnings: warnings, selection: summary(selection, hybrid: hybrid, context: context),
            repair: state.report, overlay: plan.summary
        )
    }

    /// EX-3: checks the overlay for submodules and swaps `hybrid`'s tree in, timed as its swap (E94;
    /// the check counts no swap of its own). `false` when a submodule sits in it or it cannot be
    /// written.
    static func enterOverlay(
        _ hybrid: Arm, plan: OverlayPlan, workspace: inout SwiftWorkspace, context: inout ArmContext
    ) -> Bool {
        context.request.onStep?(.building(hybrid))
        let start = context.clock.now()
        let submodule = submoduleInOverlay(plan, context: context)
        let seconds = context.clock.elapsed(since: start)
        context.book(hybrid) { $0.swap.add(seconds, times: 0) }
        return !submodule && timedSwap(&workspace, to: hybrid, context: &context)
    }

    /// EX-3: a hybrid whose overlay could not be entered.
    static func overlayFailed(_ hybrid: Arm, plan: OverlayPlan) -> ArmResult {
        ArmResult(
            arm: hybrid, status: .harnessIncompatible,
            statusDetail: "a submodule sits in the swapped test tree (EX-3)", overlay: plan.summary
        )
    }

    /// A hybrid whose pure arm did not run: it shares that arm's workspace.
    static func blocked(_ hybrid: Arm, by pure: ArmResult) -> ArmResult {
        let status: ArmStatus = pure.status == .buildFailed ? .buildFailed : .infra
        let detail = "\(pure.arm.rawValue) is \(pure.status.rawValue), and \(hybrid.rawValue) uses its workspace"
        return ArmResult(arm: hybrid, status: status, statusDetail: detail)
    }

    /// E88: a hybrid with no row to run is recorded as ran with no tests and no selection (E92);
    /// its tree is not swapped in or built, and its partner reruns nothing for it. `false` when
    /// some row is meaningful in it.
    static func skipSwap(_ hybrid: Arm, rows: [MatrixRow], packageRoot: String, context: inout ArmContext) -> Bool {
        let hybridFull = context.request.settings.hybridFull
        guard selectedRows(rows, hybrid: hybrid, preassigned: [], hybridFull: hybridFull).isEmpty else {
            return false
        }
        let runner = runner(for: hybrid, packageRoot: packageRoot, context: context)
        context.runners[hybrid] = runner
        // E92: no selection is recorded, so the partner reruns nothing for it and the report
        // reads the arm as skipped (`HybridSelectionDisclosure`).
        context.results[hybrid] = ArmResult(
            arm: hybrid, status: .ran,
            statusDetail: "no row is meaningful in \(hybrid.rawValue), so its test tree was not swapped in (EX-2)",
            channels: runner.channels, fingerprint: runner.fingerprint()
        )
        return true
    }

    /// EX-6: the pure partner runs the hybrid's selection, in its own test tree's state. E92: an
    /// empty selection (a hybrid E88 skipped, or one whose meaningful rows all had a cell from
    /// repair or a gate) is not rerun: the partner records no selection and its tree stays as it is.
    static func runPartnerSelection(_ partner: Arm, for hybrid: Arm, context: inout ArmContext) {
        guard context.results[hybrid]?.status == .ran, let selection = context.selections[hybrid],
              !selection.keys.isEmpty,
              var result = context.results[partner], result.status == .ran,
              var workspace = context.workspaces[partner.production], var runner = context.runners[partner] else {
            return
        }
        let ready = swapBack(&workspace, to: partner, context: &context)
        context.workspaces[partner.production] = workspace
        let summary = summary(selection, hybrid: hybrid, context: context)
        let preassigned = context.preassigned[partner] ?? []
        if !ready {
            let cell = CellResult(outcome: SelectionRerun.swapBackFailure(partner))
            result.selectionTests = summary.keys.map { key in
                TestRunResult(key: key, runnerID: key.description, file: nil, cell: cell)
            }
        } else {
            let phase = runner.run(selection: selection, preassigned: preassigned, step: .comparingWith(partner))
            context.bookTests(partner, runner: &runner, asSelection: true)
            let selected = preassigned.filter { selection.contains($0.key) }
            result.selectionTests = (phase.tests + selected).sorted(by: TestRunResult.precedes)
            let warnings = phase.warnings + runner.takeKeychainWarning()
            result.warnings = (result.warnings + warnings.map { "selection run: \($0)" }).sorted()
            result.isolatedReruns += phase.reruns
            // CR1 (E101): the selection run's record counts toward the pure arm's, named for the hybrid.
            result.unreproducedCrashes = UnreproducedCrash.merged(
                result.unreproducedCrashes + [phase.unreproducedCrash?.rerun(for: hybrid)].compactMap(\.self)
            )
            context.runners[partner] = runner
        }
        result.selection = summary
        context.results[partner] = result
    }

    /// Goes back to `arm`, whose tests were on disk before, and says so when they must be built again (E156).
    static func swapBack(_ workspace: inout SwiftWorkspace, to arm: Arm, context: inout ArmContext) -> Bool {
        if workspace.testsOnDisk != arm.tests {
            context.request.onStep?(.rebuilding(arm))
        }
        return timedSwap(&workspace, to: arm, context: &context)
    }

    /// ``swap(_:to:context:)``, timed (E94) and booked to `arm`, whose tree it puts on disk: the
    /// re-entry build to ``ArmTiming/rebuild``, the rest to ``ArmTiming/swap``. A tree already on
    /// disk is no swap and books nothing.
    static func timedSwap(_ workspace: inout SwiftWorkspace, to arm: Arm, context: inout ArmContext) -> Bool {
        guard workspace.testsOnDisk != arm.tests else {
            return true
        }
        _ = workspace.takeBuildTime()
        let start = context.clock.now()
        let ready = swap(&workspace, to: arm, context: context)
        let seconds = context.clock.elapsed(since: start)
        let rebuilt = workspace.takeBuildTime()
        context.book(arm) { timing in
            timing.swap.add(seconds - rebuilt.seconds)
            timing.rebuild += rebuilt
        }
        return ready
    }

    /// Puts `arm`'s test tree on disk in its production workspace: the overlay for a hybrid,
    /// the production revision's own files for a pure arm. A tree entered before has its
    /// exclusions applied again and must rebuild. `false` when it cannot be entered.
    static func swap(_ workspace: inout SwiftWorkspace, to arm: Arm, context: ArmContext) -> Bool {
        guard workspace.testsOnDisk != arm.tests else {
            return true
        }
        let hybrid = Arm(production: arm.production, tests: arm.production == .base ? .head : .base)
        guard let plan = context.plans[hybrid] else {
            return false
        }
        let request = context.request
        do {
            if arm.isHybrid {
                try HybridOverlay.apply(
                    plan, workspace: workspace, packagePrefix: request.packagePrefix,
                    repository: request.repository, testCommit: context.commit(arm.tests)
                )
            } else {
                // Back to its own tests: the swapped paths are deleted and written again, and
                // the emptied files are written over, from the production commit.
                let swapped = HybridOverlay.collapseLinks(
                    plan.swapRoots + plan.loosePaths, packageRoot: workspace.packageRoot
                )
                HybridOverlay.remove(swapped, packageRoot: workspace.packageRoot)
                let prefix = request.packagePrefix.isEmpty ? "" : request.packagePrefix + "/"
                _ = try request.repository.export(
                    context.commit(workspace.production), to: workspace.workspaceRoot,
                    paths: (swapped + plan.emptiedFiles).map { prefix + $0 }
                )
            }
        } catch {
            // Part of the overlay may be on disk: a later swap back rewrites it all.
            if arm.isHybrid {
                workspace.testsOnDisk = arm.tests
            }
            return false
        }
        workspace.testsOnDisk = arm.tests
        guard let state = workspace.states[arm.tests] else {
            return true
        }
        return workspace.reapply(state)
    }

    /// EX-3: a submodule under a path the overlay would swap, at either revision.
    static func submoduleInOverlay(_ plan: OverlayPlan, context: ArmContext) -> Bool {
        let prefix = context.request.packagePrefix.isEmpty ? "" : context.request.packagePrefix + "/"
        let paths = (plan.swapRoots + plan.loosePaths).map { prefix + $0 }
        return [Revision.base, .head].contains { revision in
            let links = try? context.request.repository.gitlinks(context.commit(revision), under: paths)
            return links.map { !$0.isEmpty } ?? true
        }
    }

    /// SW-9: tests of gated targets read HARNESS-INCOMPATIBLE with the gate's reason.
    static func gatedCells(_ side: SwiftRevisionAnalysis.Side, plan: OverlayPlan) -> [TestRunResult] {
        side.snapshot.entries.compactMap { entry in
            guard let reason = plan.gated[entry.key.module] else {
                return nil
            }
            let detail = "\(entry.key.module): \(reason) (SW-9)"
            return PendingTest(entry).result(CellResult(outcome: .harnessIncompatible(reason: detail)))
        }
    }
}
