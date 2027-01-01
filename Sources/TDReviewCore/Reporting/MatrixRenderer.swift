import Foundation

/// `td-review pr`'s report (RP-1, RP-2, RP-3): the headline first, the matrix, the evidence of the
/// rows shown, then the provenance block.
public enum MatrixRenderer {
    /// RP-3: held rows (passed on old and new code, not repeated) are collapsed unless `all`. RP-1, E136: the
    /// provenance and the timing are shortened to what this run has of its own unless `fullProvenance`.
    public static func text(_ report: MatrixReport, all: Bool, fullProvenance: Bool = false) -> String {
        if let findings = report.findings {
            return findingsText(report, findings: findings, all: all, fullProvenance: fullProvenance)
        }
        var lines = baseWarningLines(report) + headline(report.headline)
        lines.append("")

        let shown = all ? report.rows : report.rows.filter { !isHeld($0) }
        let ordered = shown.sorted(by: rowPrecedes)
        lines.append("Tests (\(report.rows.count)):")
        lines += table(ordered)
        let collapsed = report.rows.count - shown.count
        if collapsed > 0 {
            lines.append("\(collapsed) held rows collapsed (--all lists them)")
        }

        let evidence = evidenceLines(ordered)
        if !evidence.isEmpty {
            lines += ["", "Evidence:"] + evidence
        }
        lines += ["", "Provenance:"] + provenance(report)
        lines += shownWarnings(report).map { "warning: \($0)" }
        lines += timingLines(report)
        return lines.joined(separator: "\n") + "\n"
    }

    /// The report once the findings engine ran (RP-2, RP-3, E48, E49): the headline, then the
    /// table with the edits (E143), its reasons and the hunk view in TQ-6's order (E52), the evidence, the legend and
    /// the provenance.
    static func findingsText(
        _ report: MatrixReport, findings: FindingsReport, all: Bool, fullProvenance: Bool
    ) -> String {
        var lines = baseWarningLines(report)
        lines += HeadlineRenderer.lines(findings, baseBroken: report.headline.baseBroken)
        let table = ["Tests (\(report.rows.count)):"] + FindingTableRenderer.lines(report, all: all)
        let hunks = HunkViewRenderer.lines(report, all: all)
        let tables = [
            table, EditedTestsRenderer.lines(report, all: all), WhyFlaggedRenderer.lines(report, all: all),
        ]
        let sections = findings.lead.view == .table ? tables + [hunks] : [hunks] + tables
        for section in sections where !section.isEmpty {
            lines.append("")
            lines += section
        }
        // Evidence follows the table: a group's lead row only, nothing past the NZ-2 cap.
        let evidence = evidenceLines(FindingTableRenderer.shown(report, all: all).entries.map(\.lead))
        if !evidence.isEmpty {
            lines += ["", "Evidence:"] + evidence
        }
        let legend = ReportLegend.lines(report, all: all)
        if !legend.isEmpty {
            lines += [""] + legend
        }
        if fullProvenance {
            lines += ["", "Provenance:"] + provenance(report)
            lines += FindingsProvenance.lines(findings, linkage: report.linkage).map { "  · \($0)" }
        } else {
            lines += ["", ShortProvenance.heading] + ShortProvenance.lines(report, findings: findings)
        }
        lines += shownWarnings(report).map { "warning: \($0)" }
        lines += fullProvenance ? timingLines(report) : ShortProvenance.timingLines(report)
        return lines.joined(separator: "\n") + "\n"
    }

    /// D24, E99: the report's warnings as the text and the Markdown comment print them: the IN-6
    /// warning names its first three paths, and those about the known-flaky list their first ten tests (E128); each
    /// counts the rest, which the JSON lists
    /// (``MatrixReport/warnings`` keeps every warning whole). One that names a path with a control character is quoted
    /// (D22).
    static func shownWarnings(_ report: MatrixReport) -> [String] {
        KnownFlakyChangeRenderer.shown(report.warnings, of: report).map { warning in
            ClassificationTextQuoting.quotedLine(ClassificationDisclosures.shownWarning(
                warning, changedPaths: report.changedPaths, outsidePaths: report.outsidePaths,
                whereListed: ClassificationDisclosures.listedInJSON
            ))
        }
    }

    /// E134: above the headline, as every finding below it can be about somebody else's change.
    static func baseWarningLines(_ report: MatrixReport) -> [String] {
        report.baseWarnings.map { "warning: \($0)" }
    }

    /// NFR-1 (E94): the timing block, after everything that is byte-identical across runs, behind a
    /// blank line; nothing when the report carries no timing.
    static func timingLines(_ report: MatrixReport) -> [String] {
        report.timing.map { [""] + TimingRenderer.lines($0) } ?? []
    }

    /// RP-5: the report as the versioned JSON document (``PRReportDocument``, E53), keys sorted
    /// (NFR-1): every row, every cell's evidence.
    public static func json(_ report: MatrixReport) throws -> Data {
        try PRReportDocument(report).json()
    }

    /// RP-1, NFR-11: the integrity limit every report states. The arms run unsandboxed until M5
    /// (NFR-8), so code under test could tamper with what TD-Review reads.
    public static let integrityLimit = "integrity (NFR-11): the evidence holds against reward-hacking the suite, "
        + "not against code attacking the harness; arms run unsandboxed, with the access of the account "
        + "that ran TD-Review (NFR-8, NFR-9, M5)"

    /// RP-1: cache hits. No workspace or result cache is built (EX-15, the IN-2-keyed cache, is
    /// P1), so every arm is built and run from scratch and there is never a hit to report.
    public static let cacheLine = "cache hits: none (no cache is built; every arm is built and run from scratch, "
        + "EX-15)"

    /// RP-2 items 1, 2 and 4, with E100's head line after B1.
    static func headline(_ headline: MatrixHeadline) -> [String] {
        baseBrokenLines(headline) + HeadlineRenderer.headBrokenLines(headline.headBroken) + countLines(headline)
    }

    /// RP-2 item 1: B1's line, when the base is broken.
    static func baseBrokenLines(_ headline: MatrixHeadline) -> [String] {
        headline.baseBroken.map { ["Base broken (B1): \($0); no change of outcome is counted"] } ?? []
    }

    /// RP-2 items 2 and 4: k, when it is counted, and held.
    static func countLines(_ headline: MatrixHeadline) -> [String] {
        var lines: [String] = []
        if let changed = headline.changed {
            lines.append("\(changed) of \(headline.total) tests change outcome between old and new code")
        }
        let lossy = headline.heldPassedOrSkipped > 0 ? " (\(headline.heldPassedOrSkipped) passed-or-skipped)" : ""
        lines.append("held: \(headline.held)\(lossy); whether they execute the change: unknown")
        return lines
    }

    /// RP-3: a row collapses only when it is neutral: Unchanged or Support-affected, not
    /// repeated, PASS in R00 and R11, and PASS in every other cell that ran (a hybrid's DNC or
    /// HARNESS-INCOMPATIBLE cell keeps the row in the table).
    static func isHeld(_ row: MatrixRow) -> Bool {
        let ran = row.cells.filter { ![.notMeaningful, .absent].contains($0.cell.outcome) }
        return [.unchanged, .supportAffected].contains(row.changeClass) && !row.repeated
            && row.outcome(.r00) == .pass && row.outcome(.r11) == .pass
            && ran.allSatisfy { $0.cell.outcome == .pass }
    }

    /// Rows that change outcome first, then by class (D24's order), then by key.
    static func rowPrecedes(_ lhs: MatrixRow, _ rhs: MatrixRow) -> Bool {
        if lhs.changesOutcome != rhs.changesOutcome { return lhs.changesOutcome }
        let order = ClassificationRowLayout.classOrder
        let left = order.firstIndex(of: lhs.changeClass) ?? order.count
        let right = order.firstIndex(of: rhs.changeClass) ?? order.count
        if left != right { return left < right }
        return lhs.key < rhs.key
    }

    /// RP-3's columns: test, class, R00, R01, R10, R11.
    static func table(_ rows: [MatrixRow]) -> [String] {
        let header = ["test", "class"] + Arm.allCases.map(\.rawValue)
        let body = rows.map { row in
            // ID-4: the case delta follows the class, as the classify text shows it.
            [
                row.key.description + (row.repeated ? " (repeated)" : ""),
                ([row.changeClass.rawValue] + FindingTableRenderer.rowNotes(row)).joined(separator: "; "),
            ]
                + Arm.allCases.map { arm in
                    let armCell = row.cells.first { $0.arm == arm }
                    let label = armCell?.cell.outcome.label ?? "·"
                    return armCell?.fullRunCell.map { "\(label) (full run: \($0.outcome.label))" } ?? label
                }
        }
        let all = [header] + body
        let widths = header.indices.map { column in all.map { $0[column].count }.max() ?? 0 }
        return all.map { cells in
            let padded = cells.enumerated().map { index, cell in
                index == cells.count - 1 ? cell : cell.padding(toLength: widths[index], withPad: " ", startingAt: 0)
            }
            return "  " + padded.joined(separator: "  ")
        }
    }

    /// NO-2 evidence of the shown rows' cells that have issues.
    static func evidenceLines(_ rows: [MatrixRow]) -> [String] {
        rows.flatMap { row in
            row.cells.flatMap { armCell in
                armCell.cell.issues.prefix(3).flatMap { issue in
                    let place = issue.location.map { " (\($0.description))" } ?? ""
                    let line = "  \(row.key.description) \(armCell.arm.rawValue) \(armCell.cell.outcome.label): "
                        + "\(issue.message)\(place)"
                    return [line] + compilerLines(issue, of: armCell.cell).map { "    \($0)" }
                }
            }
        }
    }

    /// E145: the compiler's messages behind a cell that did not compile, each `path:line: message`: the first three,
    /// and how many more there are.
    static func compilerLines(_ issue: IssueEvidence, of cell: CellResult) -> [String] {
        guard [.dncUnit, .dncCollateral].contains(cell.outcome) else {
            return []
        }
        let more = issue.details.count - 3
        return Array(issue.details.prefix(3)) + (more > 0 ? ["and \(more) more"] : [])
    }

    /// RP-1: the versions, commits and their IN-2 partition hashes, and package; tier, arm status and
    /// key; each arm's fingerprint and channels; the repetition protocol; the pinned controls; the
    /// disclosures; the cache hits; the integrity limit.
    static func provenance(_ report: MatrixReport) -> [String] {
        let outside = !report.outsidePaths.isEmpty
        var lines = ["  \(report.header.versionLine)"]
        lines.append("  base: \(report.header.base) (\(ClassificationTextQuoting.quoted(report.header.baseSelection)))")
        lines += ArmKeyLines.trees(.base, arms: report.arms, outside: outside)
        lines.append("  head: \(report.header.head) (\(ClassificationTextQuoting.quoted(report.header.headSelection)))")
        lines += ArmKeyLines.trees(.head, arms: report.arms, outside: outside)
        lines.append("  package: \(ClassificationTextQuoting.quoted(report.header.packagePath))")
        lines.append("  tier \(report.tier.rawValue): " + report.tier.arms.map(\.rawValue).joined(separator: ", "))
        for arm in report.arms {
            lines += armStatusLines(arm)
            lines += ArmKeyLines.key(of: arm, among: report.arms, outside: outside)
            lines += armDetailLines(arm)
        }
        lines += fingerprintLines(report.arms)
        lines.append(repetitionLine(report.repetition))
        lines.append("  pinned controls (EX-11):")
        lines += report.controls.map { "    \($0.setting): may mask \($0.mayMask)" }
        lines += (report.config?.lines ?? []).map { "  \($0)" }
        lines += report.disclosures.map { "  · \($0)" }
        lines.append("  · \(cacheLine)")
        lines.append("  · \(integrityLimit)")
        return lines
    }

    /// The arm's status, and why its build failed.
    static func armStatusLines(_ arm: ArmResult) -> [String] {
        var line = "  \(arm.arm.rawValue): \(arm.status.rawValue)"
        if arm.status == .ran {
            line += ", \(arm.tests.count) tests read"
            if arm.isolatedReruns > 0 { line += ", \(arm.isolatedReruns) rerun alone (EX-9)" }
        }
        if let detail = arm.statusDetail { line += " (\(detail))" }
        return [line] + arm.buildDiagnostics.prefix(5).map { issue in
            "    " + (issue.location.map { "\($0.description): " } ?? "") + issue.message
        }
    }

    /// EX-10: the fingerprint once when every arm that has one agrees, else per arm; the
    /// channels per arm, since each arm reads its own test tree (E21).
    static func fingerprintLines(_ arms: [ArmResult]) -> [String] {
        let fingerprinted = arms.filter { !$0.fingerprint.fields.isEmpty }
        let shared = { (arm: ArmResult) in
            arm.fingerprint.fields.filter { !["pinned", "channels"].contains($0.name) }
        }
        var lines: [String] = []
        if Set(fingerprinted.map(shared)).count <= 1, let first = fingerprinted.first {
            lines += shared(first).map { "  \($0.name): \($0.value)" }
        } else {
            for arm in fingerprinted {
                lines += shared(arm).map { "  \(arm.arm.rawValue) \($0.name): \($0.value)" }
            }
        }
        for arm in fingerprinted {
            let channels = arm.fingerprint["channels"] ?? ""
            lines.append("  \(arm.arm.rawValue) channels: \(channels.isEmpty ? "none" : channels)")
        }
        return lines
    }

    /// EX-5's protocol as run.
    static func repetitionLine(_ repetition: RepetitionProtocol) -> String {
        guard max(repetition.runs, repetition.hybridRuns) > 1 else {
            return "  repetitions: none (--repeat \(repetition.runs)): no cell is rerun, so FLAKY cannot be read (EX-5)"
        }
        let hybrid = repetition.hybridRuns == repetition.runs ? "" : " (hybrid cells \(repetition.hybridRuns) times)"
        return "  repetitions: cells whose old- and new-code outcomes differ, and hybrid cells beside a red cell, are "
            + "run \(repetition.runs) times\(hybrid), each run alone in a fresh process "
            + "(\(repetition.repeatedRows) rows); \(repetition.detectionPower); P→P on both sides is not rerun (EX-5)"
    }

    /// EX-3, EX-4, EX-6: an arm's overlay, its selection and its repair rounds.
    static func armDetailLines(_ arm: ArmResult) -> [String] {
        var lines: [String] = []
        if let overlay = arm.overlay {
            let swapped = overlay.swapped.isEmpty ? "none" : overlay.swapped.joined(separator: ", ")
            let loose = overlay.loosePaths > 0 ? " and \(overlay.loosePaths) loose test file(s)" : ""
            lines.append("    tests swapped in: \(swapped)\(loose)")
            if !overlay.emptied.isEmpty {
                lines.append("    emptied: " + overlay.emptied.joined(separator: ", "))
            }
            lines += overlay.gated.map { "    HARNESS-INCOMPATIBLE: \($0.name) (\($0.reason))" }
        }
        if let line = selectionLine(arm) {
            lines.append(line)
        }
        for round in arm.repair?.rounds ?? [] {
            let build = round.target.map { "\($0) alone" } ?? "whole build"
            let tests = round.leftOut.map { "\($0.test) (\($0.file))" }.joined(separator: ", ")
            let did = [("left out", tests), ("excluded", round.excluded.joined(separator: ", "))]
                .filter { !$0.1.isEmpty }.map { "\($0) \($1)" }.joined(separator: "; ")
            lines.append("    repair round \(round.number) (\(build)) \(did) "
                + "(\(round.diagnostics) diagnostic(s), EX-4)")
        }
        lines += (arm.repair?.failedTargets ?? []).map { "    \($0.target): DNC(target) (\($0.reason))" }
        return lines
    }

    /// EX-6, E92: a pure arm's rerun of its hybrid partner's selection, read as the header's partner
    /// clause reads it (``SelectionRerun``): a selection whose tree did not rebuild is not called run.
    static func selectionLine(_ arm: ArmResult) -> String? {
        switch SelectionRerun(arm) {
        case .noSelection:
            return nil

        case .ran(let selection):
            return "    selection run for \(selection.hybrid.rawValue): \(selection.keys.count) test(s) (EX-6)"

        case .notRebuilt(let selection):
            return "    no selection run for \(selection.hybrid.rawValue): \(arm.arm.rawValue) did not rebuild with "
                + "its own test tree written back, so its \(selection.keys.count) selection test(s) read INFRA (EX-6)"
        }
    }
}
