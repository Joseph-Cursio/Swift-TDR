import Foundation

/// WL-4's terminal section (E51): `WHERE TO LOOK`, then each hunk with its symbols and, on its
/// `behavior` lines, the linked rows' level, rule, old → new cells and link method.
public enum HunkViewRenderer {
    /// The section's heading, as A.1 prints it.
    public static let heading = "WHERE TO LOOK"

    /// The hunk view for `report`; empty when the findings engine did not run.
    public static func lines(_ report: MatrixReport, all: Bool) -> [String] {
        guard report.findings != nil, let linkage = report.linkage else {
            return []
        }
        let outside = OutsideChanges(report.outsidePaths).line(name: ClassificationTextQuoting.quoted)
        return hunkLines(report, linkage: linkage, all: all) + (outside.map { ["  \($0)"] } ?? [])
    }

    private static func hunkLines(_ report: MatrixReport, linkage: LinkageReport, all: Bool) -> [String] {
        if case .notBuilt(let reason) = linkage.state {
            return [heading, "  static linkage not built (\(reason))"]
        }
        guard !linkage.hunks.isEmpty else {
            return [heading, "  no production hunks" + (report.outsidePaths.isEmpty ? "" : " in this package")]
        }
        let (entries, hidden) = HunkView.entries(report, all: all)
        let paths = FindingTableRenderer.placePaths(report)
        let width = levelWidth(entries)
        var lines = [heading]
        for entry in entries {
            lines.append(header(entry.hunk) { ShortPath.of($0, among: paths) })
            lines += behaviorLines(entry, width: width)
        }
        if hidden > 0 {
            lines.append("… \(hidden) more hunks (--all)")
        }
        return lines
    }

    /// `Money.swift:41-58  rounded()`, with `(new file)` or `(file deleted)` when the whole file is;
    /// in a modified file a head symbol the base side lacks reads `convert(_:rate:) (new function)`.
    static func header(_ hunk: ProductionHunk, shortPath: (String) -> String) -> String {
        var text = "\(shortPath(hunk.path)):\(hunk.id.lines)"
        let symbols = hunk.headSymbols.isEmpty ? hunk.baseSymbols : hunk.headSymbols
        let marksNew = hunk.change == .modified && !hunk.headSymbols.isEmpty
        var names: [String] = []
        for symbol in symbols {
            let onBase = hunk.baseSymbols.contains { $0.name == symbol.name && $0.container == symbol.container }
            let isNew = marksNew && !onBase
            let name = symbol.display + (isNew ? " (new \(symbol.kind))" : "")
            if !names.contains(name) {
                names.append(name)
            }
        }
        if !names.isEmpty {
            let more = names.count > 3 ? " +\(names.count - 3) more" : ""
            text += "  " + names.prefix(3).joined(separator: ", ") + more
        }
        switch hunk.change {
        case .added: text += "  (new file)"
        case .deleted: text += "  (file deleted)"
        default: break
        }
        return text
    }

    /// The `behavior` lines: one per linked row or group, then the collapsed and hidden counts.
    static func behaviorLines(_ entry: HunkViewEntry, width: Int) -> [String] {
        var bodies = entry.rows.map { row in
            pad(row.lead.verdict?.level.rawValue ?? "", width) + "  " + rowText(row)
        }
        if entry.hidden > 0 {
            bodies.append(pad("", width) + "  +\(entry.hidden) more linked rows (--all)")
        }
        if entry.collapsed > 0 {
            let noun = entry.collapsed == 1 ? "row links" : "rows link"
            let count = "\(entry.collapsed) \(noun) it (--all lists them)"
            bodies.append(pad(VerdictLevel.neutral.rawValue, width) + "  " + count)
        }
        if bodies.isEmpty {
            bodies.append("no test row links it")
        }
        return bodies.enumerated().map { index, body in
            ("  " + (index == 0 ? "behavior" : "        ") + "  " + body).trimmingTrailingSpaces
        }
    }

    /// `U2 LedgerTests.FormatterTests/formatsZeroAmount()  PASS → FAIL@A  [static]`; a gated row
    /// reads its reason instead of a rule and cells.
    static func rowText(_ row: HunkViewRow) -> String {
        guard let verdict = row.lead.verdict else {
            return row.lead.key.description
        }
        let primary = verdict.primaryFinding
        let more = row.count > 1 ? " +\(row.count - 1) more" : ""
        let test = row.lead.key.description + more
        let methods = "[\(row.methods.joined(separator: ", "))]"
        guard !primary.rule.isGateType else {
            return [test, primary.label, methods].joined(separator: "  ")
        }
        // The table's labels (`DNC`, not `DNC(unit)`), from the row's own cells.
        let cells = transition(primary.evidence.map { cell in
            let label = row.lead.outcome(cell.arm).map(FindingTableRenderer.tableLabel)
            return EvidenceCell(arm: cell.arm, outcome: label ?? cell.outcome)
        })
        return ["\(primary.rule.rawValue) \(test)", cells, methods].filter { !$0.isEmpty }.joined(separator: "  ")
    }

    /// Old code's cells → new code's cells (`PASS → FAIL@A`; `PASS / PASS → PASS / PASS` when a rule
    /// reads two arms on each side); a rule that reads one side only names its arms.
    static func transition(_ evidence: [EvidenceCell]) -> String {
        let old = evidence.filter { [.r00, .r01].contains($0.arm) }.map(\.outcome)
        let new = evidence.filter { [.r10, .r11].contains($0.arm) }.map(\.outcome)
        guard !old.isEmpty, !new.isEmpty else {
            return evidence.map { "\($0.arm.rawValue) \($0.outcome)" }.joined(separator: " · ")
        }
        return old.joined(separator: " / ") + " → " + new.joined(separator: " / ")
    }

    static func levelWidth(_ entries: [HunkViewEntry]) -> Int {
        var words = entries.flatMap { $0.rows.compactMap { $0.lead.verdict?.level.rawValue } }
        if entries.contains(where: { $0.collapsed > 0 }) {
            words.append(VerdictLevel.neutral.rawValue)
        }
        return words.map(\.count).max() ?? 0
    }

    private static func pad(_ text: String, _ width: Int) -> String {
        text.padding(toLength: max(width, text.count), withPad: " ", startingAt: 0)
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
