import Foundation

/// RP-3 (E48): LEVEL, TEST, CLASS, R00–R11, FINDING, WHERE TO LOOK. Neutral rows without an
/// annotation collapse; NZ-1 groups show once; NZ-2 caps the entries at ``cap``.
public enum FindingTableRenderer {
    /// NZ-2: at most this many non-neutral entries in the terminal (illustrative).
    public static let cap = 50

    /// RP-3: the finding table for `report`; `all` shows every row, uncapped and ungrouped.
    public static func lines(_ report: MatrixReport, all: Bool) -> [String] {
        let (entries, hidden) = shown(report, all: all)
        let paths = (report.linkage?.hunks ?? []).map(\.path)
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
                entries.append(.group(group, first: row))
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
        var test = row.key.description + (row.repeated ? " (repeated)" : "")
        var finding = ([verdict.map(findingText)].compactMap(\.self) + rowNotes(row)).joined(separator: " · ")
        if case .group(let group, _) = entry, let verdict {
            test = "\(test) +\(group.count - 1) more"
            finding = groupText(group, verdict: verdict, shortPath: shortPath)
        }
        let arms = Arm.allCases.map { arm -> String in
            let armCell = row.cells.first { $0.arm == arm }
            let label = (armCell?.cell.outcome).map(tableLabel) ?? "·"
            return armCell?.fullRunCell.map { "\(label) (full run: \(tableLabel($0.outcome)))" } ?? label
        }
        return [verdict?.level.rawValue ?? "", test, row.changeClass.rawValue] + arms
            + [finding, verdict.map { whereText($0, shortPath: shortPath) } ?? ""]
    }

    /// NZ-1: an Indeterminate group reads `×n <reason>`; any other `<ID> ×n <title> · <key>`, then
    /// the escalation and the annotations, as a single row would.
    static func groupText(_ group: FindingGroup, verdict: RowVerdict, shortPath: (String) -> String) -> String {
        let primary = verdict.primaryFinding
        guard !primary.rule.isGateType else {
            return "×\(group.count) " + findingText(verdict)
        }
        let key = group.keyKind == "hunks"
            ? verdict.links.map { "\(shortPath($0.hunk.path)):\($0.hunk.lines)" }.joined(separator: ", ")
            : group.keyText
        let raised = primary.escalation.map { " (\($0))" } ?? ""
        let head = "\(primary.rule.rawValue) ×\(group.count) \(primary.title)\(raised) · \(key)"
        return ([head] + verdict.annotations + primary.annotations).joined(separator: " · ")
    }

    static func tableLabel(_ outcome: Outcome) -> String {
        outcome == .dncUnit ? "DNC" : outcome.label
    }

    static func findingText(_ verdict: RowVerdict) -> String {
        let primary = verdict.primaryFinding
        let notes = verdict.annotations + primary.annotations
        let raised = primary.escalation.map { " (\($0))" } ?? ""
        return ([primary.label + raised] + notes).joined(separator: " · ")
    }

    static func whereText(_ verdict: RowVerdict, shortPath: (String) -> String) -> String {
        let primary = verdict.primaryFinding
        guard let first = primary.whereToLook.first else {
            return ""
        }
        var text = first.text(shortPath: shortPath)
        if let replacement = primary.links.replacement.first ?? primary.links.split.first {
            text += " ↔ \(replacement.name)"
        }
        if primary.whereToLook.count > 1 {
            text += " +\(primary.whereToLook.count - 1) more"
        }
        return text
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
