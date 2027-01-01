import TDReviewCore

/// §7.6–§7.8, TQ-1, WL-1: the findings engine over the finished matrix (E34–E50).
extension SwiftMatrixPipeline {
    /// Builds CL-7's hunks and WL-1's links, X3's diagnostic hunks, then evaluates every row and
    /// stores the verdicts, the findings report and the linkage in `report`.
    static func applyFindings(
        to report: inout MatrixReport,
        request: MatrixRequest,
        analysis: SwiftRevisionAnalysis,
        baseBroken: String?,
        scrubber: RunPathScrubber
    ) {
        var linkage = linkage(request, analysis: analysis, scrubber: scrubber)
        if linkage.state.isBuilt {
            linkage.diagnostics = SwiftLinkage.diagnosticHunks(
                diagnosticInputs(report.rows, scrubber: scrubber), hunks: linkage.hunks
            )
        }
        let context = findingsContext(
            report, request: request, analysis: analysis, linkage: linkage, baseBroken: baseBroken
        )
        do {
            let outcome = FindingsEngine(table: try RuleTable.standard(), context: context).evaluate(report.rows)
            report.rows = outcome.rows
            report.findings = outcome.report
            report.linkage = linkage
            report.headline.changed = outcome.report.changed
            report.headline.held = outcome.report.held
            report.headline.heldPassedOrSkipped = outcome.report.heldPassedOrSkipped
        } catch {
            report.warnings.append(scrubber.scrub("findings not evaluated: \(error)"))
        }
    }

    /// What the findings engine reads beside the rows, `.td-review.yml`'s known-flaky list included
    /// (CF-2, E60), and the head layout's test targets (SW-9, E100).
    static func findingsContext(
        _ report: MatrixReport,
        request: MatrixRequest,
        analysis: SwiftRevisionAnalysis,
        linkage: LinkageReport,
        baseBroken: String?
    ) -> FindingsContext {
        var context = FindingsContext(
            tier: report.tier, arms: report.arms, capabilities: SwiftChannelCapabilities.byFramework(),
            baseBroken: baseBroken
        )
        context.linkage = linkage
        context.changedPaths = report.changedPaths
        context.outsidePaths = report.outsidePaths
        context.knownFlaky = request.config?.knownFlaky ?? []
        context.headTestModules = analysis.head.package.layout.testModules
        return context
    }

    /// WL-1: the linkage of the analysis' committed trees; not built, with why, when git fails.
    /// Git's message names the repository's directory, so it is scrubbed as the arms are (NFR-1, E114).
    static func linkage(
        _ request: MatrixRequest, analysis: SwiftRevisionAnalysis, scrubber: RunPathScrubber
    ) -> LinkageReport {
        let input = SwiftLinkageInput(
            repository: request.repository, base: request.selection.base, head: request.selection.head,
            packagePrefix: request.packagePrefix, analysis: analysis
        )
        do {
            return try SwiftLinkage.build(input)
        } catch {
            return .notBuilt(scrubber.scrub("\(error)"))
        }
    }

    /// X3: each dropped or silenced row whose R10 cell is DNC(unit), with its diagnostics as the compiler
    /// wrote them (``RunPathScrubber/restored(_:)``).
    static func diagnosticInputs(_ rows: [MatrixRow], scrubber: RunPathScrubber) -> [SwiftDiagnosticInput] {
        rows.compactMap { row in
            guard [.dropped, .silenced].contains(row.changeClass), let cell = row.cell(.r10),
                  cell.outcome == .dncUnit else {
                return nil
            }
            return SwiftDiagnosticInput(row: row.identity, issues: cell.issues.map(scrubber.restored))
        }
    }
}
