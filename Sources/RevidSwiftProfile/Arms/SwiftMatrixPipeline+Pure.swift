import Foundation
import RevidCore

/// SW-8: the pure arms, each in its production revision's workspace, with compile repair (EX-4) and,
/// for a revision with no committed `Package.resolved`, the resolution cutoff (EX-10, SW-9).
extension SwiftMatrixPipeline {
    /// Writes `revision`'s workspace, builds and repairs it, and runs its tests once.
    static func runPure(_ revision: Revision, context: inout ArmContext) {
        let arm = Arm(production: revision, tests: revision)
        let request = context.request
        let workspaceRoot = FilePath.join(context.scratch, "\(revision.rawValue)/workspace")
        let packageRoot = FilePath.join(workspaceRoot, request.packagePrefix)
        do {
            context.exports[revision] = try request.repository.export(context.commit(revision), to: workspaceRoot)
        } catch {
            let detail = "could not write the workspace: \(error)"
            context.results[arm] = ArmResult(arm: arm, status: .infra, statusDetail: detail)
            return
        }
        let export = context.exports[revision] ?? ExportReport()
        context.disclosures += exportDisclosures(export, arm: arm, revision: revision)
        if !FileManager.default.fileExists(atPath: FilePath.join(packageRoot, ResolvedFile.name)) {
            var resolution = CutoffResolution(
                packageRoot: packageRoot, cutoff: request.settings.resolutionCutoff,
                logDirectory: FilePath.join(context.scratch, revision.rawValue),
                inactivityTimeout: request.settings.buildInactivity
            )
            if let outcome = resolution.apply() {
                context.cutoffs[revision] = outcome
                context.disclosures += outcome.disclosures(revision: revision)
            }
        }
        let side = context.analysis.side(revision)
        var workspace = SwiftWorkspace(
            production: revision, workspaceRoot: workspaceRoot, packageRoot: packageRoot,
            logDirectory: FilePath.join(context.scratch, revision.rawValue), settings: request.settings,
            scrubber: context.scrubber
        )
        let state = workspace.repair(RepairScope(PackageTargets(side.package)))
        workspace.states[revision] = state
        context.adoptPureWorkspace(workspace)
        var runner = runner(for: arm, packageRoot: packageRoot, context: context)
        let fingerprint = runner.fingerprint()
        if let failure = state.failure {
            context.results[arm] = failedBuild(
                arm, failure: failure, state: state, fingerprint: fingerprint, context: context
            )
            return
        }
        let preassigned = repairCells(side, state: state)
        context.preassigned[arm] = preassigned
        let phase = runner.run(selection: nil, preassigned: Set(preassigned.map(\.key)))
        context.runners[arm] = runner
        context.results[arm] = ArmResult(
            arm: arm, status: .ran, tests: phase.tests + preassigned, channels: runner.channels,
            fingerprint: fingerprint, isolatedReruns: phase.reruns, unreproducedCrash: phase.unreproducedCrash,
            warnings: phase.warnings, repair: state.report
        )
    }

    static func runner(for arm: Arm, packageRoot: String, context: ArmContext) -> SwiftArmRunner {
        SwiftArmRunner(
            arm: arm,
            packageRoot: packageRoot,
            side: context.analysis.side(arm.tests),
            workDirectory: FilePath.join(context.scratch, arm.rawValue),
            settings: context.request.settings,
            streamVersion: context.streamVersion,
            toolchainLine: context.toolchain,
            scrubber: context.scrubber
        )
    }

    /// A pure arm whose production code does not build. A workspace missing a submodule says
    /// nothing of the revision, so that failure is INFRA (E13).
    static func failedBuild(
        _ arm: Arm, failure: String, state: WorkspaceState, fingerprint: EnvironmentFingerprint, context: ArmContext
    ) -> ArmResult {
        let missing = context.exports[arm.production]?.missingSubmodules ?? []
        guard missing.isEmpty else {
            let detail = "the build failed and submodule(s) \(missing.joined(separator: ", ")) could not be written"
            return ArmResult(arm: arm, status: .infra, statusDetail: detail, fingerprint: fingerprint)
        }
        return ArmResult(
            arm: arm, status: .buildFailed, statusDetail: failure, fingerprint: fingerprint,
            buildLog: state.failureLog, buildDiagnostics: state.failureDiagnostics, repair: state.report
        )
    }

    /// EX-4: the cells repair gives the tests of `side`'s tree: DNC(target) in a target given
    /// up; DNC(unit) or DNC(collateral) in an excluded file (``DNCAssignment``).
    static func repairCells(_ side: SwiftRevisionAnalysis.Side, state: WorkspaceState) -> [TestRunResult] {
        let sources = Dictionary(side.sources.map { ($0.path, $0.contents) }) { first, _ in first }
        return side.snapshot.entries.compactMap { entry in
            let pending = PendingTest(entry)
            if let reason = state.failedTargets[entry.key.module] {
                let message = "test target \(entry.key.module) not loaded: \(reason) (EX-4)"
                let issue = IssueEvidence(location: nil, message: message)
                return pending.result(CellResult(outcome: .dncTarget, issues: [issue]))
            }
            guard state.excluded.contains(entry.file) else {
                return nil
            }
            let context = DNCContextFinder.context(ofTestAt: entry.span.start, in: sources[entry.file] ?? "")
            guard let outcome = DNCAssignment.outcome(
                file: entry.file, spans: [entry.span] + context, excluded: state.excluded,
                diagnosticLines: state.diagnosticLines
            ) else {
                return nil
            }
            let line = (state.diagnosticLines[entry.file] ?? []).min() ?? entry.span.start
            let issue = IssueEvidence(
                location: IssueLocation(path: entry.file, line: line),
                message: "the file did not compile in this workspace and was excluded (EX-4)"
            )
            return pending.result(CellResult(outcome: outcome, issues: [issue]))
        }
    }
}
