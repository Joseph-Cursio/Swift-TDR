import TDReviewCore

/// EX-2, EX-6, E88, E92: the header line saying what each hybrid ran and what its pure partner
/// reran for it. A line names only a run or a swap that happened: a hybrid E88 skipped says so,
/// the meaningful rows repair or a gate had already given a cell are counted apart from the
/// ones the hybrid ran, and the partner is said to have run the selection only when it did (it
/// has a selection and its tree was written back, E92), and those rows are said to compare its
/// selection cells only when the matrix does (neither arm marked INFRA by EX-10 afterwards).
enum HybridSelectionDisclosure {
    /// One line per hybrid in `arms` that ran (or that has a selection), in `arms`' order; each
    /// hybrid's partner is looked up in `arms` (the run's arms, pure ones included).
    static func lines(_ arms: [ArmResult], rows: [MatrixRow]) -> [String] {
        arms.filter(\.arm.isHybrid).compactMap { arm in
            let partner = ComparisonPairs.partner(of: arm.arm)
            return line(arm, partner: arms.first { $0.arm == partner }, rows: rows)
        }
    }

    /// E92: `arm`'s line, `partner` its pure partner's result (`nil` when it has none). A hybrid that
    /// ran with no selection is one E88 skipped (``SwiftMatrixPipeline/skipSwap``
    /// records none): its tree was never swapped in and its partner reran nothing.
    static func line(_ arm: ArmResult, partner partnerResult: ArmResult?, rows: [MatrixRow]) -> String? {
        let hybrid = arm.arm.rawValue
        guard arm.arm.isHybrid, let partner = ComparisonPairs.partner(of: arm.arm)?.rawValue else {
            return nil
        }
        guard let selection = arm.selection else {
            guard arm.status == .ran else {
                return nil
            }
            return "\(hybrid) was skipped: no row is meaningful in it, so its test tree was not swapped in, "
                + "no test ran in it and \(partner) ran no selection for it (EX-2, EX-6)"
        }
        let meaningful = SwiftMatrixPipeline.selectedRows(
            rows, hybrid: arm.arm, preassigned: [], hybridFull: selection.isFull
        )
        let considered = meaningful.compactMap { $0.key(in: arm.arm) }
        let unrun = considered.filter { !selection.contains($0) }
        let ran = selection.keys.count
        let rerun = partnerClause(partner, partnerResult, hybrid: arm)
        guard !unrun.isEmpty else {
            guard ran > 0 else {
                return "\(hybrid) ran no test: no row is meaningful in it, so \(partner) ran no selection for it "
                    + "(EX-2, EX-6)"
            }
            let scope = selection.isFull ? "the whole test tree (--hybrid-full)" : "the rows meaningful in it (EX-2)"
            return "\(hybrid) ran \(ran) test(s), \(scope); \(rerun)"
        }
        let scope = selection.isFull ? "row(s) of its test tree (--hybrid-full)" : "row(s) meaningful in it (EX-2)"
        let reasons = reasonClause(unrun, tests: arm.tests)
        guard ran > 0 else {
            return "\(hybrid) ran none of the \(considered.count) \(scope): \(reasons), so \(partner) ran no "
                + "selection for it (EX-6)"
        }
        return "\(hybrid) ran \(ran) of the \(considered.count) \(scope); the other \(unrun.count) were not run: "
            + "\(reasons); \(rerun)"
    }

    /// EX-6, E92: what the partner did with a non-empty selection, read by ``SelectionRerun`` as the
    /// provenance's arm line and the JSON arm entry read it. It ran it when it recorded the selection
    /// (``SwiftMatrixPipeline/runPartnerSelection`` does only for a partner that ran) and its own tree
    /// was written back; otherwise the clause says why it ran none.
    ///
    /// E92: what those rows read is the condition ``MatrixBuilder`` applies, from both arms' final
    /// status. A rerun's selection cells are compared only while the partner and `hybrid` both still
    /// read ran; EX-10's fingerprint check, the one step that changes an arm's status after a selection is
    /// recorded (``SwiftMatrixPipeline/comparability(_:)``), turns an arm's every cell INFRA, and a
    /// pure arm beside an INFRA hybrid gives those rows its full-run cells.
    static func partnerClause(_ partner: String, _ result: ArmResult?, hybrid: ArmResult) -> String {
        let rerun = result.map(SelectionRerun.init) ?? .noSelection
        guard let result, rerun != .noSelection else {
            if let result, result.status == .ran {
                return "\(partner) ran no selection for it (EX-6)"
            }
            let state = result.map { "is \($0.status.rawValue)" } ?? "did not run"
            return "\(partner) \(state), so it ran no selection for it (EX-6)"
        }
        let ran = rerun.ranSelection != nil
        let did = ran
            ? "\(partner) ran the same selection"
            : "\(partner) did not rebuild with its own test tree written back, so it ran no selection for it"
        let name = hybrid.arm.rawValue
        switch (result.status == .ran, hybrid.status == .ran) {
        case (true, true):
            return ran
                ? did + ", and those rows compare its selection cells (EX-6)"
                : did + " and those rows read INFRA in it (EX-6)"

        case (false, true):
            return ran
                ? did + ", but it is \(result.status.rawValue) (EX-10), so those rows read INFRA in it, not its "
                    + "selection cells (EX-6)"
                : did + " and those rows read INFRA in it (EX-6)"

        case (true, false):
            let reads = "so those rows read INFRA in \(name) and \(partner)'s full-run cells"
            return ran
                ? did + ", but \(name) is \(hybrid.status.rawValue) (EX-10), \(reads), not its selection cells (EX-6)"
                : did + "; \(name) is \(hybrid.status.rawValue) (EX-10), \(reads) (EX-6)"

        case (false, false):
            let both = "both arms are infra (EX-10), so those rows read INFRA in both (EX-6)"
            return ran ? did + ", but " + both : did + "; " + both
        }
    }

    /// Why the meaningful rows outside the selection were not run: the cell repair (EX-4) or the
    /// overlay's gate (SW-9) gave each of them in the hybrid's workspace.
    static func reasonClause(_ keys: [TestKey], tests: [TestRunResult]) -> String {
        let gated = keys.count { key in
            if case .harnessIncompatible = MatrixBuilder.reading(for: key, in: tests)?.cell?.outcome {
                return true
            }
            return false
        }
        let repaired = keys.count - gated
        var parts: [String] = []
        if repaired > 0 {
            parts.append("\(repaired) read DNC after repair (EX-4)")
        }
        if gated > 0 {
            parts.append("\(gated) read HARNESS-INCOMPATIBLE from a gated target (SW-9)")
        }
        return parts.joined(separator: " and ")
    }
}
