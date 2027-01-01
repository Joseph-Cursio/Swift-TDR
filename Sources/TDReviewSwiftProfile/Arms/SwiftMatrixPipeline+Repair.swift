import TDReviewCore

/// EX-4: what compile repair left without a result, and why, in the cells and the header.
extension SwiftMatrixPipeline {
    /// EX-4: the cells repair gives the tests of `side`'s tree: DNC(target) in a target given
    /// up; DNC(unit) for a test left out of its file (E145); DNC(unit) or DNC(collateral) in an excluded file
    /// (``DNCAssignment``). An assertion helper the test folds is part of its body (SW-11, E106): a diagnostic in its
    /// declaration, in the test's file or in another excluded file, gives DNC(unit). The issue's details are
    /// the compiler's diagnostics in the test's body or context, which X3 reads (E46, E97), or for DNC(collateral)
    /// those on the line that decided that the file was excluded (E145).
    static func repairCells(_ side: SwiftRevisionAnalysis.Side, state: WorkspaceState) -> [TestRunResult] {
        let sources = Dictionary(side.sources.map { ($0.path, $0.contents) }) { first, _ in first }
        let tests = Dictionary(grouping: side.snapshot.entries, by: \.file).mapValues { $0.map(RepairTest.init) }
        return side.snapshot.entries.compactMap { entry in
            let pending = PendingTest(entry)
            if let reason = state.failedTargets[entry.key.module] {
                let message = "test target \(entry.key.module) not loaded: \(reason) (EX-4)"
                let issue = IssueEvidence(location: nil, message: message)
                return pending.result(CellResult(outcome: .dncTarget, issues: [issue]))
            }
            let isLeftOut = state.leftOut[entry.file]?.contains(entry.span) ?? false
            guard isLeftOut || state.excluded.contains(entry.file) else {
                return nil
            }
            let context = DNCContextFinder.context(ofTestAt: entry.span.start, in: sources[entry.file] ?? "")
            let helpers = entry.fold?.helpers ?? []
            let spans = [entry.span] + context + helpers.filter { $0.file == entry.file }.map(\.span)
            let elsewhere = helpers.filter { $0.file != entry.file }
            let inFile = dncOutcome(entry.file, spans: spans, helpersElsewhere: elsewhere, state: state)
            guard let outcome = isLeftOut ? .dncUnit : inFile else {
                return nil
            }
            let issue = outcome == .dncUnit
                ? unitIssue(entry, spans: spans, helpersElsewhere: elsewhere, state: state)
                : collateralIssue(entry, tests: tests[entry.file] ?? [], state: state)
            return pending.result(CellResult(outcome: outcome, issues: [issue]))
        }
    }

    /// EX-4, E97: why a test whose body or context, `spans` and `helpersElsewhere`, holds an error was not built.
    private static func unitIssue(
        _ entry: InventoryEntry, spans: [LineSpan], helpersElsewhere: [FoldedHelper], state: WorkspaceState
    ) -> IssueEvidence {
        let lines = (state.diagnosticLines[entry.file] ?? []).sorted()
        let own = lines.first { line in spans.contains { $0.start <= line && line <= $0.end } }
        return IssueEvidence(
            location: IssueLocation(path: entry.file, line: own ?? lines.first ?? entry.span.start),
            message: "the test did not compile in this workspace and was left out (EX-4)",
            details: state.diagnostics(in: entry.file, spans: spans)
                + helpersElsewhere.flatMap { state.diagnostics(in: $0.file, spans: [$0.span]) }
        )
    }

    /// E145: why a test that holds no error was not built: the error that had its file excluded, and where it is.
    private static func collateralIssue(
        _ entry: InventoryEntry, tests: [RepairTest], state: WorkspaceState
    ) -> IssueEvidence {
        let line = state.decidingLine(in: entry.file, tests: tests) ?? entry.span.start
        let span = LineSpan(start: line, end: line)
        let holder = tests.first { $0.span.start <= line && line <= $0.span.end }
        return IssueEvidence(
            location: IssueLocation(path: entry.file, line: line),
            message: "its file did not compile in this workspace and was excluded, for an error in "
                + "\(holder?.name ?? "code outside its tests") (EX-4)",
            details: state.diagnostics(in: entry.file, spans: [span])
        )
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

    /// E145: why files were emptied whole although their errors are in tests. Counts only (NFR-14).
    private static func wholeFileLines(_ repairs: [RepairReport]) -> [String] {
        let all = repairs.flatMap(\.wholeFiles)
        let needed = Set(all.filter { $0.buildFailure == nil }.flatMap(\.files))
        var lines: [String] = []
        if !needed.isEmpty {
            lines.append("\(needed.count) file(s) were emptied since other code needs a test that would have been left "
                + "out, as an override or a list of tests does (EX-4)")
        }
        for failure in Set(all.compactMap(\.buildFailure)).sorted() {
            let files = Set(all.filter { $0.buildFailure == failure }.flatMap(\.files))
            lines.append("\(files.count) file(s) were emptied since leaving single tests out "
                + "gave no build: \(failure) (EX-4)")
        }
        return lines
    }

    /// E145: whether the row's file was emptied since the rest didn't build without single tests. A file of its own for
    /// the code that does not compile would not help there: the rest would not build either.
    private static func isEmptiedForABuild(_ row: MatrixRow, in arm: Arm, arms: [ArmResult]) -> Bool {
        let repair = arms.first { $0.arm == arm }?.repair
        return repair?.wholeFiles.contains { $0.buildFailure != nil && $0.files.contains(row.file) } ?? false
    }

    /// EX-4, NO-5, E145: what repair does, what would give the tests it cost a result, and that swiftbuild reports
    /// failing files a few at a time.
    static func repairDisclosures(_ arms: [ArmResult], rows: [MatrixRow]) -> [String] {
        let repairs = arms.compactMap(\.repair).filter(\.repaired)
        guard !repairs.isEmpty else {
            return []
        }
        var lines = [
            "a test that does not compile in an arm is left out of its workspace and reads DNC(unit); a file with an "
                + "error outside its tests, or in a test that can't be left out alone, is emptied, and its other tests "
                + "read DNC(collateral); "
                + "the tests that run are as written: none is edited, stubbed or generated (EX-4, NO-5)",
        ]
        if repairs.contains(where: { !$0.excluded.isEmpty }) {
            lines.append("a file is emptied after the first build that names such an error, so a test whose own error "
                + "the compiler had not yet reported reads DNC(collateral), not DNC(unit) (EX-4)")
        }
        lines += wholeFileLines(repairs)
        let collateral = rows.count { row in
            row.cells.contains { cell in
                cell.cell.outcome == .dncCollateral && !isEmptiedForABuild(row, in: cell.arm, arms: arms)
            }
        }
        if collateral > 0 {
            lines.append("\(collateral) test(s) read DNC(collateral): they could be judged if the code that does not "
                + "compile were in a file of its own, with the tests that need it (EX-4)")
        }
        if repairs.contains(where: { $0.rounds.count > 1 }) {
            lines.append("Swift 6.4's build system reports a few failing files per build, and which ones varies "
                + "between runs, so the rounds and their exclusions may differ between runs (EX-4)")
        }
        return lines
    }
}
