import Foundation
import Gherkin
import TDReviewCore
import TDReviewSwiftProfile

/// Judges a pull request as `td-review pr` does it, with the scenario's results in place of the runs. Everything else
/// is TD-Review's: which test got which kind of edit, which changed code it names, the findings and the headline.
///
/// `CommandStepsTests` compares the report with the one the command prints.
struct PullRequestJudge {
    let repository: PullRequestRepository
    let results: GivenResults
    let options: ConfigWorld.Options
    /// The tier when neither the command line nor `.td-review.yml` has one.
    let tier: Tier
    let buildFailed: Set<Revision>

    /// The report, and every test with its change class.
    func judge() throws -> (report: MatrixReport, classes: [ClassifiedRow]) {
        let git = GitRepository(root: repository.root.path)
        let package = repository.files.package
        let selection = try RevisionSelection.resolve(in: git, base: options.base, head: nil)
        let loaded = try ConfigLoader.load(
            repository: git, base: selection.base, head: selection.head, packagePrefix: package,
            explicitPath: options.file.map { repository.package.appendingPathComponent($0).path }
        )
        try SwiftDeterminismControls.checkConfigured(loaded.config, origin: loaded.file.label)
        let config = ResolvedConfig(commandLine: options.values, config: loaded.config, file: loaded.file)
        let analysis = try SwiftClassification.analyze(
            repository: git, base: selection.base, head: selection.head, packagePrefix: package,
            declarations: config.declarations
        )
        var report = try matrix(of: analysis, selection: selection, config: config)
        report.add(loaded)
        report.config = config.report
        var linkage = try SwiftLinkage.build(SwiftLinkageInput(
            repository: git, base: selection.base, head: selection.head, packagePrefix: package, analysis: analysis
        ))
        linkage.diagnostics = SwiftLinkage.diagnosticHunks(Self.compileErrors(report.rows), hunks: linkage.hunks)
        var context = FindingsContext(
            tier: report.tier, arms: report.arms, capabilities: SwiftChannelCapabilities.byFramework(),
            baseBroken: report.headline.baseBroken
        )
        context.linkage = linkage
        context.changedPaths = report.changedPaths
        context.outsidePaths = report.outsidePaths
        context.knownFlaky = config.knownFlaky
        context.headTestModules = analysis.head.package.layout.testModules
        let judged = FindingsEngine(table: try RuleTable.standard(), context: context).evaluate(report.rows)
        report.rows = judged.rows
        report.findings = judged.report
        report.linkage = linkage
        return (report, analysis.result.rows)
    }

    /// The rows with the scenario's results, and the arms that gave them, before the rules judge them. The cells that
    /// flipped are run again (EX-5) and give the same each time.
    private func matrix(
        of analysis: SwiftRevisionAnalysis, selection: RevisionSelection, config: ResolvedConfig
    ) throws -> MatrixReport {
        let entry = config.entries.first { $0.key == "tier" }
        let runTier = entry?.source == "profile default" ? tier : Tier(rawValue: config.tier) ?? tier
        let file = GivenResults.brokenFile(analysis.result.changedPaths)
        var rows = try results.applied(to: MatrixBuilder(tier: runTier, arms: []).rows(for: analysis.result))
            .map { GivenResults.addBuildError(in: file, to: $0, of: buildFailed) }
        let ran = try results.arms(of: rows, tier: runTier, buildFailed: buildFailed, analysis: analysis)
        let baseBroken = MatrixBuilder(tier: runTier, arms: ran).baseBroken(rows)
        try GivenResults.checkCells(rows, tier: runTier, baseBroken: baseBroken != nil)
        try RunChecks.flakyCells(rows, isRunAgain: baseBroken == nil && !buildFailed.contains(.head))
        let arms = RowWorld.arms(ran, baseBroken: baseBroken)
        let builder = MatrixBuilder(tier: runTier, arms: arms, lossyFrameworks: ["xctest"])
            .decidingBaseBroken(baseBroken)
        for index in rows.indices {
            rows[index].changesOutcome = MatrixBuilder.changesOutcome(rows[index], tier: runTier)
        }
        if config.repetitions > 1 {
            let requests = builder.repeatRequests(rows)
            rows = try LaterRuns().joined(to: rows, requests: requests, tier: runTier, runs: config.repetitions)
        }
        return MatrixReport(
            header: ClassificationHeader(
                selection: selection, packagePath: repository.files.package, toolVersion: GivenResults.toolVersion,
                profile: SwiftProfile.name, profileVersion: SwiftProfile.version
            ),
            tier: runTier, headline: builder.headline(rows), rows: rows, arms: arms,
            repetition: RepetitionProtocol(runs: config.repetitions, repeatedRows: rows.count(where: \.repeated)),
            controls: SwiftDeterminismControls.controls, changedPaths: analysis.result.changedPaths,
            disclosures: analysis.result.disclosures.map { line in
                line == ClassificationDisclosures.notBuilt ? ClassificationDisclosures.notBuiltForPR : line
            },
            warnings: ClassificationDisclosures.selectionWarnings(selection) + analysis.result.warnings,
            baseWarnings: selection.baseWarnings, outsidePaths: analysis.result.outsidePaths
        )
    }

    /// What the compiler said of each dropped or silenced test that doesn't compile on the new code (X3, E46).
    private static func compileErrors(_ rows: [MatrixRow]) -> [SwiftDiagnosticInput] {
        rows.compactMap { row in
            guard [.dropped, .silenced].contains(row.changeClass), let cell = row.cell(.r10),
                  cell.outcome == .dncUnit else {
                return nil
            }
            return SwiftDiagnosticInput(row: row.identity, issues: cell.issues)
        }
    }
}
