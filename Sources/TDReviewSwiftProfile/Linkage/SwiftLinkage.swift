import TDReviewCore

/// The Swift profile's linkage (CL-7, WL-1, X3; E44–E46): production hunks with their changed
/// symbols, each row's `[static]` links, the module reach C4 reads, and X3's diagnostic hunks.
///
/// Call contract for `td-review pr` (``SwiftMatrixPipeline``):
/// 1. after ``SwiftClassification/analyze(repository:base:head:packagePrefix:)``, call
///    ``build(_:)`` with the same repository, commits, prefix and the analysis. It reads only
///    committed objects (NFR-4), runs nothing (NFR-8) and needs no arm. A thrown ``GitError``
///    may be turned into ``LinkageReport/notBuilt(_:)``.
/// 2. after the matrix and its repeats, call ``diagnosticHunks(_:hunks:)`` with every dropped or
///    silenced row whose R10 cell is DNC(unit), and the report's hunks; store the result in
///    ``LinkageReport/diagnostics``.
public enum SwiftLinkage {
    /// CL-7 and WL-1: the production hunks of the revision pair and every row's `[static]` links.
    ///
    /// - Production hunks come from the classification's `production` changed paths, diffed in
    ///   process (``LineDiff``); each records its changed symbols per side (``SwiftChangedSymbols``)
    ///   and its production module from the layout (head layout, base for a deleted file).
    /// - A test version links a hunk when a name it references (body, DNC context, helpers,
    ///   the tests it calls, E123; ``SwiftReferenceCollector``) equals a changed symbol's name on the same side, in a
    ///   module its test target reaches (``SwiftStaticLinker``). A row unions its versions
    ///   (``SwiftStaticLinker/sides(of:)``); only rows with a link are listed.
    /// - `moduleReach` is the head side's (``SwiftModuleReach``); `nil` when the head manifest is
    ///   not static. Each side read by convention filters nothing and adds one disclosure line.
    ///
    /// - Returns: A report in state `.built`, with no diagnostics (see ``diagnosticHunks(_:hunks:)``).
    /// - Throws: ``GitError`` when git fails to list a tree or read a blob.
    public static func build(_ input: SwiftLinkageInput) throws -> LinkageReport {
        let analysis = input.analysis
        let files = try SwiftCommittedFiles.read(input)
        let hunks = SwiftProductionDiff.hunks(analysis, files: files)
        let sameCode = SwiftProductionDiff.sameCodeFiles(analysis, files: files)
        let baseReach = SwiftModuleReach.reach(of: analysis.base.package)
        let headReach = SwiftModuleReach.reach(of: analysis.head.package)
        let unfiltered = [(Revision.base, baseReach), (Revision.head, headReach)].filter { $0.1 == nil }.map(\.0)
        guard !hunks.isEmpty else {
            return LinkageReport(
                state: .built, hunks: [], moduleReach: headReach, disclosures: disclosures(unfiltered: unfiltered),
                sameCodeFiles: sameCode
            )
        }
        let base = SwiftLinkageSide(
            revision: .base,
            analysis: analysis.base,
            supportFiles: files.supportFiles(at: .base, layout: analysis.base.package.layout)
        )
        let head = SwiftLinkageSide(
            revision: .head,
            analysis: analysis.head,
            supportFiles: files.supportFiles(at: .head, layout: analysis.head.package.layout)
        )
        let rows = analysis.result.rows.compactMap { row -> RowHunkLinks? in
            let sides = SwiftStaticLinker.sides(of: row.changeClass)
            let links = SwiftStaticLinker.links(
                base: sides.contains(.base) ? base.matches(of: row.baseKey, span: row.baseSpan, hunks: hunks) : [:],
                head: sides.contains(.head) ? head.matches(of: row.headKey, span: row.headSpan, hunks: hunks) : [:]
            )
            return links.isEmpty ? nil : RowHunkLinks(row: row.identity, links: links, changeClass: row.changeClass)
        }
        return LinkageReport(
            state: .built,
            hunks: hunks,
            rows: rows,
            moduleReach: headReach,
            disclosures: disclosures(unfiltered: unfiltered),
            sameCodeFiles: sameCode
        )
    }

    /// X3 (E46): for each input row, the changed base hunks its R10 DNC(unit) diagnostics name
    /// (``SwiftDiagnosticNames``): a hunk whose base symbol a diagnostic refers to, by name and, for
    /// a member, by the type the diagnostic names (E97). Every input
    /// row gets an entry, empty when the diagnostics name no changed symbol; inputs of one row
    /// are merged. Sorted by row.
    ///
    /// - Parameters:
    ///   - inputs: Each dropped or silenced row with an R10 DNC(unit) cell, and that cell's issues.
    ///   - hunks: ``LinkageReport/hunks`` from ``build(_:)``.
    public static func diagnosticHunks(
        _ inputs: [SwiftDiagnosticInput],
        hunks: [ProductionHunk]
    ) -> [RowDiagnosticHunks] {
        var issues: [RowIdentity: [IssueEvidence]] = [:]
        for input in inputs {
            issues[input.row, default: []] += input.issues
        }
        return issues
            .map { row, issues in
                RowDiagnosticHunks(
                    row: row,
                    hunks: SwiftDiagnosticNames.hunks(
                        referencedBy: SwiftDiagnosticNames.references(in: issues), in: hunks
                    )
                )
            }
            .sorted()
    }

    /// D19, E45: one line when either side's targets come from the SwiftPM convention, so its
    /// `[static]` links have no module filter.
    static func disclosures(unfiltered: [Revision]) -> [String] {
        guard !unfiltered.isEmpty else {
            return []
        }
        let sides = unfiltered.map(\.rawValue).joined(separator: " and ")
        return [
            "[static] links not filtered by production module at \(sides): "
                + "targets mapped by SwiftPM convention, so their dependencies are not known (D19, E45)",
        ]
    }
}
