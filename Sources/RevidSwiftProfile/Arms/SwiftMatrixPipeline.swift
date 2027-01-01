import Foundation
import RevidCore

/// `revid pr`: classifies the package between two commits, builds and runs the tier's arms in
/// scratch workspaces, repeats the cells that flipped and joins everything into the matrix
/// (EX-1–EX-6, EX-9, EX-10, EX-13, SW-8, SW-9, SW-11, NFR-4, NFR-7).
///
/// One workspace per production revision hosts its pure arm, then its hybrid (SW-8). Each phase
/// is timed with the request's monotonic clock into the report's separate timing block (NFR-1,
/// NFR-15, SM-8, E94), never into the arms, rows or anything else the report is built from; the
/// block also says how long the machine slept during the run (E95).
public enum SwiftMatrixPipeline {
    /// FI-10: XCTest under SwiftPM reads a skip and an expected failure as a pass.
    static let lossyFrameworks: Set<String> = [SwiftArmRunner.xctest]

    /// Classifies, runs the tier's arms, repeats what flipped and builds the report.
    ///
    /// - Throws: ``UnsupportedToolchainError`` when the toolchain has no supported stream
    ///   version; the classification's git and manifest errors.
    public static func run(_ request: MatrixRequest) throws -> MatrixReport {
        let clock = request.clock
        let started = clock.mark()
        let analysis = try analysis(request)
        let classificationSeconds = clock.elapsed(since: started.now)
        let toolchain = SwiftToolchain.versionLine(environment: ProcessInfo.processInfo.environment)
        let streamVersion = try pinnedStreamVersion(toolchain: toolchain)

        let runName = UUID().uuidString
        let scratch = FilePath.join(request.settings.scratchRoot, runName)
        CleanupRegistry.shared.installSignalHandlers()
        CleanupRegistry.shared.register(directory: scratch, isKept: request.settings.keepWorkspaces)
        CleanupRegistry.shared.register { removeLockFiles(ofRun: runName) }
        try ScratchRuns.claim(scratch, isKept: request.settings.keepWorkspaces)
        let locale = LocaleProbe.run(
            request.settings.localeProbe, directory: FilePath.join(scratch, "locale-probe"),
            configured: request.settings.testVariables
        )
        defer {
            if !request.settings.keepWorkspaces {
                try? FileManager.default.removeItem(atPath: scratch)
            }
            removeLockFiles(ofRun: runName)
            CleanupRegistry.shared.unregister(directory: scratch)
            CleanupRegistry.shared.waitIfInterrupted()
        }

        var context = ArmContext(
            scratch: scratch, analysis: analysis, streamVersion: streamVersion, toolchain: toolchain, request: request
        )
        context.locale = locale
        runPure(.base, context: &context)
        runPure(.head, context: &context)
        let headRan = context.results[.r11]?.status == .ran
        let pureBuilder = MatrixBuilder(tier: .zero, arms: Array(context.results.values))
        let pureRows = pureBuilder.rows(for: analysis.result)
        let baseBroken = pureBuilder.baseBroken(pureRows)
        runHybrids(pureRows, context: &context)

        var matrix = matrix(request, analysis: analysis, baseBroken: baseBroken, context: &context)
        let findingsStart = clock.now()
        applyFindings(
            to: &matrix, request: request, analysis: analysis, baseBroken: baseBroken, scrubber: context.scrubber
        )
        let findingsSeconds = clock.elapsed(since: findingsStart)
        matrix.config = request.config?.report
        matrix.timing = timing(
            context, classificationSeconds: classificationSeconds, findingsSeconds: findingsSeconds,
            totalSeconds: clock.elapsed(since: started.now), headRan: headRan
        )
        matrix.timing?.suspendedSeconds = clock.suspendedSeconds(since: started)
        return matrix
    }

    /// The arms keyed and scrubbed, the matrix's rows with EX-5's repeats, and the report before
    /// the findings engine runs.
    static func matrix(
        _ request: MatrixRequest, analysis: SwiftRevisionAnalysis, baseBroken: String?, context: inout ArmContext
    ) -> MatrixReport {
        let scrubber = context.scrubber
        let tool = Self.header(request).versionLine
        let arms = comparability(request.tier.arms.compactMap { context.results[$0] }).map(scrubber.scrub)
            .map { keyed($0, analysis: analysis, tool: tool) }
            .map { withCutoff($0, cutoffs: context.cutoffs) }
        for arm in arms {
            context.results[arm.arm] = arm
        }
        let builder = MatrixBuilder(tier: request.tier, arms: arms, lossyFrameworks: lossyFrameworks)
            .decidingBaseBroken(baseBroken)
        var rows = builder.rows(for: analysis.result)
        let requests = builder.repeatRequests(rows)
        let settings = request.settings
        let repeating = !requests.isEmpty && max(settings.repetitions, settings.hybridRepetitions) > 1
        if repeating {
            rows = repeatCells(rows, requests: requests, context: &context).map(scrubber.scrub)
        }
        return report(
            request, context: context, builder: builder, rows: rows, repeatedRows: rows.count(where: \.repeated)
        )
    }

    /// NFR-15, SM-8 (E94): the run's timing block: the tier's arms in arm order, and SM-8's head
    /// build+test from R11 when it built and ran its tests (`headRan`, R11's status after its own
    /// run; EX-10's comparability, applied later, does not change what it cost).
    static func timing(
        _ context: ArmContext,
        classificationSeconds: Double,
        findingsSeconds: Double,
        totalSeconds: Double,
        headRan: Bool
    ) -> RunTiming {
        let arms = context.request.tier.arms.map { context.timing[$0] ?? ArmTiming(arm: $0) }
        return RunTiming(
            totalSeconds: totalSeconds, classificationSeconds: classificationSeconds, findingsSeconds: findingsSeconds,
            arms: arms, headBuildTestSeconds: headRan ? context.timing[.r11]?.buildAndTestSeconds : nil
        )
    }

    /// The classification `request` runs on, with `.revid.yml`'s declarations (CF-1, E59) and
    /// the support scope (CL-2, SW-14).
    static func analysis(_ request: MatrixRequest) throws -> SwiftRevisionAnalysis {
        try SwiftClassification.analyze(
            repository: request.repository, base: request.selection.base, head: request.selection.head,
            packagePrefix: request.packagePrefix, declarations: request.config?.declarations ?? .empty,
            supportScope: request.supportScope
        )
    }

    /// SW-2: the stream version pinned for `toolchain`, the `swift --version` line.
    ///
    /// - Throws: ``UnsupportedToolchainError`` when no supported stream version is pinned for it.
    static func pinnedStreamVersion(toolchain: String) throws -> String {
        guard let version = SwiftToolchain.majorMinor(toolchain).flatMap(SwiftTestingStreamVersion.pinned) else {
            throw UnsupportedToolchainError(versionLine: toolchain)
        }
        return version
    }

    /// RP-1–RP-3: the report for the rows and arms.
    static func report(
        _ request: MatrixRequest,
        context: ArmContext,
        builder: MatrixBuilder,
        rows: [MatrixRow],
        repeatedRows: Int
    ) -> MatrixReport {
        let arms = request.tier.arms.compactMap { builder.arms[$0] }
        let selection = request.selection
        let analysis = context.analysis
        let armWarnings = arms.flatMap { arm in arm.warnings.map { "\(arm.arm.rawValue): \($0)" } }
        let report = MatrixReport(
            header: header(request), tier: request.tier,
            headline: builder.headline(rows),
            rows: rows,
            arms: arms,
            repetition: RepetitionProtocol(
                runs: request.settings.repetitions, repeatedRows: repeatedRows,
                hybridRuns: request.settings.hybridRepetitions
            ),
            controls: SwiftDeterminismControls.controls(configured: request.settings.describedVariables),
            changedPaths: analysis.result.changedPaths,
            disclosures: analysis.result.disclosures.map(prDisclosure)
                + context.disclosures.map(context.scrubber.redact)
                + runDisclosures(tier: request.tier, arms: arms, rows: rows, analysis: analysis)
                + propertyBasedDisclosures(context)
                + SwiftBuildEnvironment.disclosures(
                    requested: request.settings.passedVariables, pinned: request.settings.pinned
                ),
            warnings: ClassificationDisclosures.selectionWarnings(selection) + analysis.result.warnings + armWarnings
                + [
                    context.locale.warning,
                    SwiftBuildEnvironment.failureHint(
                        arms: arms.filter { $0.status == .buildFailed }.map(\.arm.rawValue)
                    ),
                ]
                .compactMap(\.self),
            baseWarnings: selection.baseWarnings, outsidePaths: analysis.result.outsidePaths
        )
        return RoutineDisclosures.marked(report)
    }

    /// RP-1: the report's header: commits, package, tool and profile versions.
    static func header(_ request: MatrixRequest) -> ClassificationHeader {
        ClassificationHeader(
            selection: request.selection,
            packagePath: request.packagePrefix,
            toolVersion: request.toolVersion,
            profile: SwiftProfile.name,
            profileVersion: SwiftProfile.version
        )
    }

    /// IN-2: `arm` with its key, from its revisions' partition hashes, its fingerprint as run and
    /// `tool`, the header's version line (revid's and the profile's versions).
    static func keyed(_ arm: ArmResult, analysis: SwiftRevisionAnalysis, tool: String) -> ArmResult {
        var keyed = arm
        keyed.key = ArmKey(
            arm: arm.arm, base: analysis.base.partitions, head: analysis.head.partitions,
            fingerprint: arm.fingerprint, tool: tool
        )
        return keyed
    }

    /// EX-10, SW-9: `arm` with its production revision's resolution cutoff, when that revision has
    /// no committed `Package.resolved` (a hybrid builds in its production revision's workspace).
    /// A cutoff whose resolve failed was not applied, so it stamps nothing.
    static func withCutoff(_ arm: ArmResult, cutoffs: [Revision: CutoffOutcome]) -> ArmResult {
        var stamped = arm
        stamped.resolutionCutoff = cutoffs[arm.arm.production]?.appliedDay
        return stamped
    }

    /// SW-1's note, §12.10: the dropped-throw line when a row is randomised and a workspace
    /// resolved an affected swift-property-based pin.
    static func propertyBasedDisclosures(_ context: ArmContext) -> [String] {
        let anyRandomised = context.analysis.result.rows.contains { $0.flags.contains(.randomisedInputs) }
        let line = PropertyBasedPin.disclosure(
            pins: context.propertyBasedPins, anyRandomised: anyRandomised, toolchain: context.toolchain
        )
        return line.map { [$0] } ?? []
    }

    /// The classification's "not built" line, as `revid pr` reads it: the findings engine applies
    /// CL-8 and builds CL-7's hunks.
    static func prDisclosure(_ line: String) -> String {
        line == ClassificationDisclosures.notBuilt ? ClassificationDisclosures.notBuiltForPR : line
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

    /// RP-1: what the tier leaves out and how the channels read; §12.10's first property-test
    /// library line (E98).
    static func runDisclosures(
        tier: Tier, arms: [ArmResult], rows: [MatrixRow], analysis: SwiftRevisionAnalysis
    ) -> [String] {
        var lines: [String] = []
        if !tier.arms.contains(.r01) {
            lines.append("tier \(tier.rawValue): R01 not run, so whether new and modified tests tell old code "
                + "from new is not shown (EX-1)")
        }
        if !tier.arms.contains(.r10) {
            lines.append("tier \(tier.rawValue): R10 not run, so whether the new code meets the old tests "
                + "(dropped, silenced and support-affected rows) is not shown (EX-1)")
        }
        lines += HybridSelectionDisclosure.lines(arms, rows: rows)
        let libraryTargets = PropertyTestLibrary.causeTargets(base: analysis.base, head: analysis.head)
        lines += PropertyTestLibrary.disclosure(rows: rows, targets: libraryTargets).map { [$0] } ?? []
        lines += repairDisclosures(arms)
        let entries = analysis.base.snapshot.entries + analysis.head.snapshot.entries
        if entries.contains(where: { $0.framework == SwiftArmRunner.xctest }) {
            lines.append("XCTest rows are read from --parallel xUnit: an XCTSkip or an expected failure reads PASS "
                + "(passed-or-skipped, SW-3)")
        }
        return lines
    }

    /// EX-4, NO-5: what repair does, and that swiftbuild reports failing files a few at a time.
    static func repairDisclosures(_ arms: [ArmResult]) -> [String] {
        let repairs = arms.compactMap(\.repair).filter(\.repaired)
        guard !repairs.isEmpty else {
            return []
        }
        var lines = [
            "files that do not compile in an arm are emptied in its workspace and their tests read DNC; "
                + "no test is edited, stubbed or generated (EX-4, NO-5)",
        ]
        lines.append("a file is emptied after the first build that names its errors, so a test whose own error "
            + "the compiler had not yet reported reads DNC(collateral), not DNC(unit) (EX-4)")
        if repairs.contains(where: { $0.rounds.count > 1 }) {
            lines.append("Swift 6.4's build system reports a few failing files per build, and which ones varies "
                + "between runs, so the rounds and their exclusions may differ between runs (EX-4)")
        }
        return lines
    }
}
