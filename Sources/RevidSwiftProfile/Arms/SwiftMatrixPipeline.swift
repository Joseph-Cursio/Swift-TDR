import Foundation
import RevidCore

/// `revid pr`: classifies the package between two commits, builds and runs the tier's arms in
/// scratch workspaces, repeats the cells that flipped and joins everything into the matrix
/// (EX-1, EX-5, EX-9, EX-10, EX-13, NFR-4, NFR-7).
///
/// Only Tier 0 (R00 + R11) is built: the hybrid arms come next.
public enum SwiftMatrixPipeline {
    /// FI-10: XCTest under SwiftPM reads a skip and an expected failure as a pass.
    static let lossyFrameworks: Set<String> = [SwiftArmRunner.xctest]

    /// Classifies, runs the tier's arms, repeats what flipped and builds the report.
    ///
    /// - Throws: ``UnsupportedTierError`` for Tier 1 or 2; ``UnsupportedToolchainError`` when the
    ///   toolchain has no supported stream version; the classification's git and manifest errors.
    public static func run(_ request: MatrixRequest) throws -> MatrixReport {
        guard request.tier == .zero else {
            throw UnsupportedTierError(tier: request.tier)
        }
        let selection = request.selection
        let analysis = try SwiftClassification.analyze(
            repository: request.repository, base: selection.base, head: selection.head,
            packagePrefix: request.packagePrefix
        )
        let toolchain = SwiftToolchain.versionLine(environment: ProcessInfo.processInfo.environment)
        guard let streamVersion = SwiftToolchain.majorMinor(toolchain).flatMap(SwiftTestingStreamVersion.pinned) else {
            throw UnsupportedToolchainError(versionLine: toolchain)
        }

        let runName = UUID().uuidString
        let scratch = FilePath.join(request.settings.scratchRoot, runName)
        CleanupRegistry.shared.installSignalHandlers()
        CleanupRegistry.shared.register(directory: scratch)
        CleanupRegistry.shared.register { removeLockFiles(ofRun: runName) }
        try ScratchRuns.claim(scratch)
        defer {
            if !request.settings.keepWorkspaces {
                try? FileManager.default.removeItem(atPath: scratch)
            }
            removeLockFiles(ofRun: runName)
            CleanupRegistry.shared.unregister(directory: scratch)
            CleanupRegistry.shared.waitIfInterrupted()
        }

        var context = ArmContext(
            scratch: scratch, analysis: analysis, streamVersion: streamVersion, toolchain: toolchain
        )
        let scrubber = RunPathScrubber(scratch: scratch)
        let arms = comparability(runArms(request, context: &context)).map(scrubber.scrub)
        let builder = MatrixBuilder(tier: request.tier, arms: arms, lossyFrameworks: lossyFrameworks)
        var rows = builder.rows(for: analysis.result)
        var flipped = MatrixBuilder.rowsToRepeat(rows)
        if request.settings.repetitions > 1, !flipped.isEmpty {
            rows = repeatCells(
                rows, flipped: flipped, arms: arms, runners: &context.runners, settings: request.settings
            ).map(scrubber.scrub)
        } else {
            flipped = []
        }

        return report(request, context: context, arms: arms, rows: rows, repeatedRows: flipped.count)
    }

    /// RP-1–RP-3: the report for the rows and arms.
    static func report(
        _ request: MatrixRequest,
        context: ArmContext,
        arms: [ArmResult],
        rows: [MatrixRow],
        repeatedRows: Int
    ) -> MatrixReport {
        let selection = request.selection
        let analysis = context.analysis
        let header = ClassificationHeader(
            selection: selection,
            packagePath: request.packagePrefix,
            toolVersion: request.toolVersion,
            profile: SwiftProfile.name,
            profileVersion: SwiftProfile.version
        )
        let armWarnings = arms.flatMap { arm in arm.warnings.map { "\(arm.arm.rawValue): \($0)" } }
        return MatrixReport(
            header: header,
            tier: request.tier,
            headline: MatrixBuilder(tier: request.tier, arms: arms, lossyFrameworks: lossyFrameworks).headline(rows),
            rows: rows,
            arms: arms,
            repetition: RepetitionProtocol(runs: request.settings.repetitions, repeatedRows: repeatedRows),
            controls: SwiftDeterminismControls.controls,
            changedPaths: analysis.result.changedPaths,
            disclosures: analysis.result.disclosures + context.disclosures
                + runDisclosures(tier: request.tier, arms: arms, analysis: analysis),
            warnings: ClassificationDisclosures.selectionWarnings(selection) + analysis.result.warnings + armWarnings
        )
    }

    /// Writes each arm's workspace and runs it (EX-5 phase 1).
    static func runArms(_ request: MatrixRequest, context: inout ArmContext) -> [ArmResult] {
        var arms: [ArmResult] = []
        for arm in request.tier.arms {
            let revision = arm.production
            let commit = revision == .base ? request.selection.base : request.selection.head
            let workDirectory = FilePath.join(context.scratch, arm.rawValue)
            let workspace = FilePath.join(workDirectory, "workspace")
            let packageRoot = FilePath.join(workspace, request.packagePrefix)
            let export: ExportReport
            do {
                export = try request.repository.export(commit, to: workspace)
            } catch {
                let detail = "could not write the workspace: \(error)"
                arms.append(ArmResult(arm: arm, status: .infra, statusDetail: detail))
                continue
            }
            context.disclosures += exportDisclosures(export, arm: arm, revision: revision)
            if !FileManager.default.fileExists(atPath: FilePath.join(packageRoot, "Package.resolved")) {
                context.disclosures.append("\(revision.rawValue) has no committed Package.resolved: "
                    + "\(arm.rawValue) resolved dependencies to the newest versions its manifest allows "
                    + "(EX-10's date cutoff is not built)")
            }
            var runner = SwiftArmRunner(
                arm: arm,
                packageRoot: packageRoot,
                side: context.analysis.side(arm.tests),
                workDirectory: workDirectory,
                settings: request.settings,
                streamVersion: context.streamVersion,
                toolchainLine: context.toolchain
            )
            var result = runner.run()
            if result.status == .buildFailed, !export.missingSubmodules.isEmpty {
                // E13: the workspace lacks a submodule, so the failure says nothing of the revision.
                result.status = .infra
                result.statusDetail = "the build failed and submodule(s) "
                    + export.missingSubmodules.joined(separator: ", ") + " could not be written"
            }
            arms.append(result)
            context.runners[arm] = runner
        }
        return arms
    }

    /// NFR-7: SwiftPM's lock files for the run's workspaces, in the system temporary directory.
    static func removeLockFiles(ofRun name: String) {
        let temporary = FileManager.default.temporaryDirectory.path
        for lock in ScratchRuns.lockFiles(ofRun: name, in: temporary) {
            try? FileManager.default.removeItem(atPath: lock)
        }
    }

    /// E13: what the arm's workspace could not hold exactly.
    static func exportDisclosures(_ export: ExportReport, arm: Arm, revision: Revision) -> [String] {
        var lines: [String] = []
        if !export.caseCollisions.isEmpty {
            let groups = export.caseCollisions.map { $0.joined(separator: " / ") }.joined(separator: "; ")
            lines.append("\(revision.rawValue) has paths that differ only in case (\(groups)): on a case-insensitive "
                + "file system \(arm.rawValue)'s workspace holds the last of each")
        }
        if !export.missingSubmodules.isEmpty {
            let missing = export.missingSubmodules.joined(separator: ", ")
            lines.append("\(arm.rawValue): submodule(s) \(missing) left empty: "
                + "the checkout has no repository with the recorded commit")
        }
        return lines
    }

    /// EX-10: arms whose fingerprints differ are not compared: the later arm's cells read INFRA.
    static func comparability(_ arms: [ArmResult]) -> [ArmResult] {
        guard let reference = arms.first(where: { $0.status == .ran }) else {
            return arms
        }
        return arms.map { arm in
            let differences = arm.fingerprint.differences(from: reference.fingerprint).filter { $0 != "channels" }
            guard arm.status == .ran, !differences.isEmpty else {
                return arm
            }
            var mismatched = arm
            mismatched.status = .infra
            mismatched.statusDetail = "fingerprint differs from \(reference.arm.rawValue): "
                + differences.joined(separator: ", ")
            return mismatched
        }
    }

    /// EX-5 phase 2: reruns the flipped rows' cells `repetitions − 1` more times in fresh
    /// processes and folds each cell with its repeats.
    static func repeatCells(
        _ rows: [MatrixRow],
        flipped: [MatrixRow],
        arms: [ArmResult],
        runners: inout [Arm: SwiftArmRunner],
        settings: ArmSettings
    ) -> [MatrixRow] {
        var repeats: [Arm: [[TestRunResult]]] = [:]
        for (arm, var runner) in runners {
            let firstRun = arms.first { $0.arm == arm }?.tests ?? []
            let tests = flipped.compactMap { $0.key(in: arm) }.compactMap { key in
                MatrixBuilder.reading(for: key, in: firstRun).map(PendingTest.init)
            }
            repeats[arm] = runner.repeated(tests, times: settings.repetitions - 1)
            runners[arm] = runner
        }
        let flippedKeys = Set(flipped.map(\.key))
        return rows.map { row in
            guard flippedKeys.contains(row.key) else {
                return row
            }
            var updated = row
            updated.cells = row.cells.map { armCell in
                guard let runs = repeats[armCell.arm] else {
                    return armCell
                }
                guard let key = row.key(in: armCell.arm) else {
                    return armCell
                }
                let cells = runs.compactMap { MatrixBuilder.reading(for: key, in: $0)?.cell }
                return ArmCell(arm: armCell.arm, cell: RepetitionProtocol.combine(armCell.cell, repeats: cells))
            }
            updated.repeated = true
            updated.changesOutcome = MatrixBuilder.changesOutcome(updated)
            return updated
        }
    }

    /// RP-1: what the tier leaves out and how the channels read.
    static func runDisclosures(tier: Tier, arms: [ArmResult], analysis: SwiftRevisionAnalysis) -> [String] {
        var lines: [String] = []
        let skipped = Arm.allCases.filter { !tier.arms.contains($0) }.map(\.rawValue)
        if !skipped.isEmpty {
            lines.append("tier \(tier.rawValue): \(skipped.joined(separator: " and ")) not run, so nothing that reads "
                + "them is shown: whether new and modified tests tell old code from new, and whether the new code "
                + "meets the old tests (EX-1)")
        }
        let entries = analysis.base.snapshot.entries + analysis.head.snapshot.entries
        if entries.contains(where: { $0.framework == SwiftArmRunner.xctest }) {
            lines.append("XCTest rows are read from --parallel xUnit: an XCTSkip or an expected failure reads PASS "
                + "(passed-or-skipped, SW-3)")
        }
        if arms.contains(where: \.unreproducedCrash) {
            lines.append("a test process crashed and no test crashed when run alone (CR1): a concurrency defect, "
                + "or harness instability")
        }
        return lines
    }
}
