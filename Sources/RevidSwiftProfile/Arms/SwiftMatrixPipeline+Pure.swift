import Foundation
import RevidCore

/// SW-8: the pure arms, each in its production revision's workspace, with compile repair (EX-4) and,
/// for a revision with no committed `Package.resolved`, the resolution cutoff (EX-10, SW-9).
extension SwiftMatrixPipeline {
    /// Writes `revision`'s workspace, builds and repairs it, and runs its tests once, booking each
    /// phase's wall time to the arm (E94).
    static func runPure(_ revision: Revision, context: inout ArmContext) {
        let arm = Arm(production: revision, tests: revision)
        let request = context.request
        let workspaceRoot = FilePath.join(context.scratch, "\(revision.rawValue)/workspace")
        let packageRoot = FilePath.join(workspaceRoot, request.packagePrefix)
        guard writeWorkspace(arm, to: workspaceRoot, context: &context) else {
            return
        }
        if !FileManager.default.fileExists(atPath: FilePath.join(packageRoot, ResolvedFile.name)) {
            resolveUnderCutoff(arm, packageRoot: packageRoot, context: &context)
        }
        let side = context.analysis.side(revision)
        var workspace = SwiftWorkspace(
            production: revision, workspaceRoot: workspaceRoot, packageRoot: packageRoot,
            logDirectory: FilePath.join(context.scratch, revision.rawValue), settings: request.settings,
            scrubber: context.scrubber, clock: context.clock
        )
        for tests in [Revision.base, .head] {
            workspace.linkedNames[tests] = context.analysis.side(tests).package.linkedNames
        }
        let state = context.repair(arm, RepairScope(PackageTargets(side.package)), workspace: &workspace)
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
        let phase = runner.run(selection: nil, preassigned: preassigned)
        let warnings = phase.warnings + runner.takeKeychainWarning()
        context.bookTests(arm, runner: &runner)
        context.runners[arm] = runner
        context.results[arm] = ArmResult(
            arm: arm, status: .ran, tests: phase.tests + preassigned, channels: runner.channels,
            fingerprint: fingerprint, isolatedReruns: phase.reruns,
            unreproducedCrashes: phase.unreproducedCrash.map { [$0] } ?? [],
            warnings: warnings, repair: state.report
        )
    }

    /// NFR-4: writes `arm`'s production revision to `workspaceRoot`, timed (E94); `false`, with the
    /// arm INFRA, when it cannot be written.
    static func writeWorkspace(_ arm: Arm, to workspaceRoot: String, context: inout ArmContext) -> Bool {
        let revision = arm.production
        let request = context.request
        let start = context.clock.now()
        let exported = Result { try request.repository.export(context.commit(revision), to: workspaceRoot) }
        let seconds = context.clock.elapsed(since: start)
        context.book(arm) { $0.export.add(seconds) }
        switch exported {
        case .success(let report):
            context.exports[revision] = report
            context.disclosures += exportDisclosures(report, arm: arm, revision: revision)
            return true

        case .failure(let error):
            let detail = "could not write the workspace: \(error)"
            context.results[arm] = ArmResult(arm: arm, status: .infra, statusDetail: detail)
            return false
        }
    }

    /// EX-10, SW-9: resolves a revision with no committed `Package.resolved` under the cutoff in its
    /// workspace, timed (E94).
    static func resolveUnderCutoff(_ arm: Arm, packageRoot: String, context: inout ArmContext) {
        let revision = arm.production
        let settings = context.request.settings
        var resolution = CutoffResolution(
            packageRoot: packageRoot, cutoff: settings.resolutionCutoff,
            logDirectory: FilePath.join(context.scratch, revision.rawValue),
            inactivityTimeout: settings.buildInactivity,
            environment: SwiftBuildEnvironment.environment(requested: settings.passedVariables)
        )
        let start = context.clock.now()
        let outcome = resolution.apply()
        let seconds = context.clock.elapsed(since: start)
        context.book(arm) { $0.resolution.add(seconds) }
        if let outcome {
            context.cutoffs[revision] = outcome
            context.disclosures += outcome.disclosures(revision: revision)
        }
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
            scrubber: context.scrubber,
            clock: context.clock,
            locale: context.locale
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
    /// up; DNC(unit) or DNC(collateral) in an excluded file (``DNCAssignment``). An assertion
    /// helper the test folds is part of its body (SW-11, E106): a diagnostic in its declaration,
    /// in the test's file or in another excluded file, gives DNC(unit). The issue's details are
    /// the compiler's diagnostics in the test's body or context, which X3 reads (E46, E97).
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
            let helpers = entry.fold?.helpers ?? []
            let spans = [entry.span] + context + helpers.filter { $0.file == entry.file }.map(\.span)
            let elsewhere = helpers.filter { $0.file != entry.file }
            guard let outcome = dncOutcome(entry.file, spans: spans, helpersElsewhere: elsewhere, state: state) else {
                return nil
            }
            let line = (state.diagnosticLines[entry.file] ?? []).min() ?? entry.span.start
            let issue = IssueEvidence(
                location: IssueLocation(path: entry.file, line: line),
                message: "the file did not compile in this workspace and was excluded (EX-4)",
                details: state.diagnostics(in: entry.file, spans: spans)
                    + elsewhere.flatMap { state.diagnostics(in: $0.file, spans: [$0.span]) }
            )
            return pending.result(CellResult(outcome: outcome, issues: [issue]))
        }
    }

    /// EX-4, SW-11: ``DNCAssignment``'s outcome for a test in `file`, raised to DNC(unit) when a
    /// folded assertion helper declared in another excluded file has a diagnostic (E106).
    private static func dncOutcome(
        _ file: String, spans: [LineSpan], helpersElsewhere: [FoldedHelper], state: WorkspaceState
    ) -> Outcome? {
        let own = DNCAssignment.outcome(
            file: file, spans: spans, excluded: state.excluded, diagnosticLines: state.diagnosticLines
        )
        guard own == .dncCollateral else {
            return own
        }
        let helperHit = helpersElsewhere.contains { helper in
            DNCAssignment.outcome(
                file: helper.file, spans: [helper.span], excluded: state.excluded,
                diagnosticLines: state.diagnosticLines
            ) == .dncUnit
        }
        return helperHit ? .dncUnit : own
    }
}
