import Foundation
import RevidCore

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
        if drift.unreadButUnchanged {
            context.disclosures.append(Self.unchangedManifestDisclosure)
        }
        for hybrid in hybrids {
            enter(hybrid, rows: rows, gated: drift.gated, context: &context)
            if let partner = ComparisonPairs.partner(of: hybrid) {
                runPartnerSelection(partner, for: hybrid, context: &context)
            }
        }
    }

    /// E86: the header line when a manifest that is not static is the same at both revisions.
    static let unchangedManifestDisclosure = "the manifest is not static but is the same at both revisions, so no "
        + "target declaration differs (SW-9); the hybrids swap the test roots found by SwiftPM convention, and "
        + "test-support targets outside Tests/ stay at the production revision unless .revid.yml declares them (D19)"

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
        guard !submoduleInOverlay(plan, context: context), swap(&workspace, to: hybrid, context: context) else {
            context.workspaces[production] = workspace
            context.results[hybrid] = ArmResult(
                arm: hybrid, status: .harnessIncompatible,
                statusDetail: "a submodule sits in the swapped test tree (EX-3)", overlay: plan.summary
            )
            return
        }
        let state = workspace.repair(RepairScope(PackageTargets(testSide.package), only: Set(plan.swappedTargets)))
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
            ? ChannelPhase() : runner.run(selection: selection, preassigned: Set(preassigned.map(\.key)))
        context.runners[hybrid] = runner
        context.results[hybrid] = ArmResult(
            arm: hybrid, status: .ran, tests: phase.tests + preassigned, channels: runner.channels,
            fingerprint: fingerprint, isolatedReruns: phase.reruns, unreproducedCrash: phase.unreproducedCrash,
            warnings: phase.warnings, selection: summary(selection, hybrid: hybrid, context: context),
            repair: state.report, overlay: plan.summary
        )
    }

    /// A hybrid whose pure arm did not run: it shares that arm's workspace.
    static func blocked(_ hybrid: Arm, by pure: ArmResult) -> ArmResult {
        let status: ArmStatus = pure.status == .buildFailed ? .buildFailed : .infra
        let detail = "\(pure.arm.rawValue) is \(pure.status.rawValue), and \(hybrid.rawValue) uses its workspace"
        return ArmResult(arm: hybrid, status: status, statusDetail: detail)
    }

    /// E88: a hybrid with no row to run is recorded as ran with no tests; its tree is not swapped
    /// in or built, so the partner's selection run finds its own tree on disk. `false` when some
    /// row is meaningful in it.
    static func skipSwap(_ hybrid: Arm, rows: [MatrixRow], packageRoot: String, context: inout ArmContext) -> Bool {
        let hybridFull = context.request.settings.hybridFull
        guard selectedRows(rows, hybrid: hybrid, preassigned: [], hybridFull: hybridFull).isEmpty else {
            return false
        }
        let runner = runner(for: hybrid, packageRoot: packageRoot, context: context)
        let selection = TestSelection(rowKeys: [], swiftTesting: [], xctest: [])
        context.selections[hybrid] = selection
        context.runners[hybrid] = runner
        context.results[hybrid] = ArmResult(
            arm: hybrid, status: .ran,
            statusDetail: "no row is meaningful in \(hybrid.rawValue), so its test tree was not swapped in (EX-2)",
            channels: runner.channels, fingerprint: runner.fingerprint(),
            selection: summary(selection, hybrid: hybrid, context: context)
        )
        return true
    }

    /// EX-6: the pure partner runs the hybrid's selection, in its own test tree's state.
    static func runPartnerSelection(_ partner: Arm, for hybrid: Arm, context: inout ArmContext) {
        guard context.results[hybrid]?.status == .ran, let selection = context.selections[hybrid],
              var result = context.results[partner], result.status == .ran,
              var workspace = context.workspaces[partner.production], var runner = context.runners[partner] else {
            return
        }
        let ready = swap(&workspace, to: partner, context: context)
        context.workspaces[partner.production] = workspace
        let summary = summary(selection, hybrid: hybrid, context: context)
        let preassigned = context.preassigned[partner] ?? []
        if !ready {
            let cell = CellResult(outcome: .infra(raw: "the \(partner.rawValue) workspace did not rebuild as before"))
            result.selectionTests = summary.keys.map { key in
                TestRunResult(key: key, runnerID: key.description, file: nil, cell: cell)
            }
        } else {
            let phase = selection.keys.isEmpty
                ? ChannelPhase() : runner.run(selection: selection, preassigned: Set(preassigned.map(\.key)))
            let selected = preassigned.filter { selection.contains($0.key) }
            result.selectionTests = (phase.tests + selected).sorted(by: TestRunResult.precedes)
            result.warnings = (result.warnings + phase.warnings.map { "selection run: \($0)" }).sorted()
            result.isolatedReruns += phase.reruns
            context.runners[partner] = runner
        }
        result.selection = summary
        context.results[partner] = result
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
