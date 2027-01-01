import Foundation

/// RP-3 (E48): LEVEL, TEST, CLASS, R00–R11, FINDING, WHERE TO LOOK. Neutral rows without an
/// annotation collapse; NZ-1 groups show once; NZ-2 caps the entries at ``cap``.
public enum FindingTableRenderer {
    /// NZ-2: at most this many non-neutral entries in the terminal (illustrative).
    public static let cap = 50

    /// RP-3: the finding table for `report`; `all` shows every row, uncapped and ungrouped.
    public static func lines(_ report: MatrixReport, all: Bool) -> [String] {
        let (entries, hidden) = shown(report, all: all)
        let paths = placePaths(report)
        var lines = table(entries) { ShortPath.of($0, among: paths) }
        if hidden > 0 {
            lines.append("… \(hidden) more (--all)")
        }
        let collapsed = report.rows.filter(collapses)
        let held = collapsed.count { $0.verdict?.primary == .u01 }
        if !all, !collapsed.isEmpty {
            let others = collapsed.count - held
            let other = others > 0 ? " and \(others) other neutral" : ""
            lines.append("… \(held) held\(other) rows collapsed (--all)")
        }
        return lines
    }

    /// RP-3: the paths the report's places are shortened against.
    static func placePaths(_ report: MatrixReport) -> [String] {
        ShortPath.all(rows: report.rows, changedPaths: report.changedPaths, hunks: report.linkage?.hunks ?? [])
    }

    /// The entries the table shows, in order, and how many rows the NZ-2 cap hid. `all` shows every
    /// row, ungrouped and uncapped.
    static func shown(_ report: MatrixReport, all: Bool) -> (entries: [FindingTableEntry], hidden: Int) {
        let rows = report.rows.filter { all || !collapses($0) }
        var entries = all ? rows.map(FindingTableEntry.row) : grouped(rows, groups: report.findings?.groups ?? [])
        entries.sort { precedes($0.lead, $1.lead) }
        guard !all, entries.count > cap else {
            return (entries, 0)
        }
        return (Array(entries.prefix(cap)), entries.dropFirst(cap).reduce(0) { $0 + $1.rowCount })
    }

    /// RP-3: a row whose primary is neutral and that carries no row annotation collapses. ID-4's
    /// case delta is a row annotation too.
    static func collapses(_ row: MatrixRow) -> Bool {
        guard let verdict = row.verdict else {
            return false
        }
        return verdict.level == .neutral && verdict.annotations.isEmpty && rowNotes(row).isEmpty
    }

    /// The row's classification annotations the finding column carries after the finding: ID-4's
    /// static case delta (`1 case added (static)`). No case-level outcome is claimed.
    static func rowNotes(_ row: MatrixRow) -> [String] {
        [row.caseDelta?.annotation].compactMap(\.self)
    }

    /// Primary level, then rows counted in k, then D24's class order, then key.
    static func precedes(_ lhs: MatrixRow, _ rhs: MatrixRow) -> Bool {
        let left = lhs.verdict?.level ?? .neutral
        let right = rhs.verdict?.level ?? .neutral
        if left != right { return left < right }
        let leftK = lhs.verdict?.countsInK ?? false
        let rightK = rhs.verdict?.countsInK ?? false
        if leftK != rightK { return leftK }
        return MatrixRenderer.rowPrecedes(lhs, rhs)
    }

    static func grouped(_ rows: [MatrixRow], groups: [FindingGroup]) -> [FindingTableEntry] {
        var shown: Set<String> = []
        var entries: [FindingTableEntry] = []
        for row in rows.sorted(by: precedes) {
            guard let id = row.verdict?.group, let group = groups.first(where: { $0.id == id }) else {
                entries.append(.row(row))
                continue
            }
            if shown.insert(id).inserted {
                let findings = rows.filter { $0.verdict?.group == id }.compactMap(\.verdict?.primaryFinding)
                entries.append(.group(group, first: row, shared: FindingTableEntry.Shared(findings)))
            }
        }
        return entries
    }

    static func table(_ entries: [FindingTableEntry], shortPath: (String) -> String) -> [String] {
        let header = ["LEVEL", "TEST", "CLASS"] + Arm.allCases.map(\.rawValue) + ["FINDING", "WHERE TO LOOK"]
        let body = entries.map { entry in cells(entry, shortPath: shortPath) }
        let all = [header] + body
        let widths = header.indices.map { column in all.map { $0[column].count }.max() ?? 0 }
        return all.map { cells in
            let padded = cells.enumerated().map { index, cell in
                index == cells.count - 1 ? cell : cell.padding(toLength: widths[index], withPad: " ", startingAt: 0)
            }
            return ("  " + padded.joined(separator: "  ")).trimmingTrailingSpaces
        }
    }

    static func cells(_ entry: FindingTableEntry, shortPath: (String) -> String) -> [String] {
        let row = entry.lead
        let verdict = row.verdict
        var test = row.key.description
        let parts = [verdict.map(findingText), repeats(row)].compactMap(\.self) + rowNotes(row)
        var finding = parts.joined(separator: " · ")
        if case let .group(group, _, shared) = entry {
            test = "\(test) +\(group.count - 1) more"
            finding = groupText(group, lead: row, remarks: shared.remarks, shortPath: shortPath)
        }
        let arms = Arm.allCases.map { cellLabel(row, $0) }
        return [verdict?.level.rawValue ?? "", test, row.changeClass.rawValue] + arms
            + [finding, whereText(entry, shortPath: shortPath)]
    }

    /// EX-5, E136: how many runs agree, and in which cells if not in all that ran; `nil` when none was repeated or the
    /// runs differ, which its FLAKY cell says. A group says nothing of its rows' repeats.
    static func repeats(_ row: MatrixRow) -> String? {
        let ran = row.cells.filter { ![.notMeaningful, .absent].contains($0.cell.outcome) }
        let agreeing = ran.filter { $0.runs > 1 }
        guard let runs = agreeing.map(\.runs).min() else {
            return nil
        }
        let arms = agreeing.count == ran.count ? "" : agreeing.map(\.arm.rawValue).joined(separator: ", ")
        return "\(arms.isEmpty ? "" : arms + ": ")\(runs) runs agree"
    }

    /// What `row` did in `arm`, and in that arm's full run when it did something else there (EX-6); `·` for no cell.
    static func cellLabel(_ row: MatrixRow, _ arm: Arm) -> String {
        let armCell = row.cells.first { $0.arm == arm }
        let label = (armCell?.cell.outcome).map(tableLabel) ?? "·"
        return armCell?.fullRunCell.map { "\(label) (full run: \(tableLabel($0.outcome)))" } ?? label
    }

    /// NZ-1: an Indeterminate group reads `×n <reason>`; any other `<ID> ×n <title> · <key>`, then
    /// the escalation and the annotations, as a single row would. The support files are
    /// the lead's, which every member of a support group shares; each is quoted, as any file can be one (E125).
    static func groupText(
        _ group: FindingGroup, lead: MatrixRow, remarks: [FindingRemark], shortPath: (String) -> String
    ) -> String {
        guard let verdict = lead.verdict else {
            return ""
        }
        let primary = verdict.primaryFinding
        guard !primary.rule.isGateType else {
            return "×\(group.count) " + findingText(verdict)
        }
        let key = switch group.keyKind {
        case "hunks":
            verdict.links.map { "\(shortPath($0.hunk.path)):\($0.hunk.lines)" }.joined(separator: ", ")

        case "support":
            lead.facts.supportPaths.map { ClassificationTextQuoting.quoted(shortPath($0)) }.joined(separator: ", ")

        default:
            group.keyText
        }
        let raised = primary.escalation.map { " (\($0))" } ?? ""
        let head = "\(primary.rule.rawValue) ×\(group.count) \(primary.title)\(raised) · \(key)"
        return ([head] + verdict.shownAnnotations + primary.annotations + remarks.map(\.text)).joined(separator: " · ")
    }

    static func tableLabel(_ outcome: Outcome) -> String {
        outcome == .dncUnit ? "DNC" : outcome.label
    }

    static func findingText(_ verdict: RowVerdict) -> String {
        let primary = verdict.primaryFinding
        let notes = verdict.shownAnnotations + primary.annotations + primary.remarks.map(\.text)
        let raised = primary.escalation.map { " (\($0))" } ?? ""
        return ([primary.label + raised] + notes).joined(separator: " · ")
    }

    /// The entry's places, then `+n more`; a replacement or split partner stands beside the hunk it covers,
    /// never beside a helper's file.
    static func whereText(_ entry: FindingTableEntry, shortPath: (String) -> String) -> String {
        let (shown, more) = entry.places
        let links = entry.lead.verdict?.primaryFinding.links
        let partner = (links?.replacement.first ?? links?.split.first).map { " ↔ \($0.name)" } ?? ""
        let texts = shown.map { $0.text(shortPath: shortPath) + ($0.isHelperFile ? "" : partner) }
        return texts.joined(separator: ", ") + (more > 0 ? " +\(more) more" : "")
    }
}

private extension String {
    var trimmingTrailingSpaces: String {
        var text = self
        while text.last == " " {
            text.removeLast()
        }
        return text
    }
}
