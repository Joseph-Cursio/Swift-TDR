import Foundation

/// `revid pr`'s report (RP-1, RP-2, RP-3): the headline first, the matrix, the evidence of the
/// rows shown, then the provenance block.
public enum MatrixRenderer {
    /// RP-3: held rows (passed on old and new code, not repeated) are collapsed unless `all`.
    public static func text(_ report: MatrixReport, all: Bool) -> String {
        var lines = headline(report.headline)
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
        lines += report.warnings.map { "warning: \($0)" }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The whole report as JSON, keys sorted (NFR-1): every row, every cell's evidence.
    public static func json(_ report: MatrixReport) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(report)
    }

    /// RP-2 items 1, 2 and 4.
    static func headline(_ headline: MatrixHeadline) -> [String] {
        var lines: [String] = []
        if let broken = headline.baseBroken {
            lines.append("Base broken (B1): \(broken); no change of outcome is counted")
        }
        if let changed = headline.changed {
            lines.append("\(changed) of \(headline.total) tests change outcome between old and new code")
        }
        let lossy = headline.heldPassedOrSkipped > 0 ? " (\(headline.heldPassedOrSkipped) passed-or-skipped)" : ""
        lines.append("held: \(headline.held)\(lossy); whether they execute the change: unknown")
        return lines
    }

    static func isHeld(_ row: MatrixRow) -> Bool {
        [.unchanged, .supportAffected].contains(row.changeClass) && !row.repeated
            && row.outcome(.r00) == .pass && row.outcome(.r11) == .pass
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
            [row.key.description + (row.repeated ? " (repeated)" : ""), row.changeClass.rawValue]
                + Arm.allCases.map { row.outcome($0)?.label ?? "·" }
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
                armCell.cell.issues.prefix(3).map { issue in
                    let place = issue.location.map { " (\($0.description))" } ?? ""
                    return "  \(row.key.description) \(armCell.arm.rawValue) \(armCell.cell.outcome.label): "
                        + "\(issue.message)\(place)"
                }
            }
        }
    }

    /// RP-1: the versions, commits and package; tier and arm status; each arm's fingerprint and
    /// channels; the repetition protocol; the pinned controls; and the disclosures.
    static func provenance(_ report: MatrixReport) -> [String] {
        var lines = [
            "  \(report.header.versionLine)",
            "  base: \(report.header.base) (\(report.header.baseSelection))",
            "  head: \(report.header.head) (\(report.header.headSelection))",
            "  package: \(report.header.packagePath)",
            "  tier \(report.tier.rawValue): " + report.tier.arms.map(\.rawValue).joined(separator: ", "),
        ]
        for arm in report.arms {
            var line = "  \(arm.arm.rawValue): \(arm.status.rawValue)"
            if arm.status == .ran {
                line += ", \(arm.tests.count) tests read"
                if arm.isolatedReruns > 0 { line += ", \(arm.isolatedReruns) rerun alone (EX-9)" }
            }
            if let detail = arm.statusDetail { line += " (\(detail))" }
            lines.append(line)
            lines += arm.buildDiagnostics.prefix(5).map { issue in
                "    " + (issue.location.map { "\($0.description): " } ?? "") + issue.message
            }
        }
        lines += fingerprintLines(report.arms)
        lines.append(repetitionLine(report.repetition))
        lines.append("  pinned controls (EX-11):")
        lines += report.controls.map { "    \($0.setting): may mask \($0.mayMask)" }
        lines += report.disclosures.map { "  · \($0)" }
        return lines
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

    /// EX-5's protocol as run: only Unchanged rows are compared on R00 and R11 at Tier 0.
    static func repetitionLine(_ repetition: RepetitionProtocol) -> String {
        guard repetition.runs > 1 else {
            return "  repetitions: none (--repeat \(repetition.runs)): no cell is rerun, so FLAKY cannot be read (EX-5)"
        }
        return "  repetitions: unchanged rows whose R00 and R11 differ are run \(repetition.runs) times, "
            + "each run alone in a fresh process (\(repetition.repeatedRows) rows); \(repetition.detectionPower); "
            + "other rows are not rerun (EX-5)"
    }
}
