/// RP-4's findings table (A.2, E56): Level, Test, Class, old code, new code, Finding, Where to
/// look. Entries are RP-3's (neutral rows without an annotation collapse, NZ-1 groups show once)
/// in the terminal's order; the levels above `verify` lead under NZ-2's cap, the rest go in one
/// `<details>` section per level.
enum MarkdownFindingTable {
    static let header = ["Level", "Test", "Class", "old code", "new code", "Finding", "Where to look"]

    /// NZ-2: suspicious-or-above entries shown in the comment.
    static let cap = 5

    /// The entries the table and the level sections draw from, in the terminal's order, grouped.
    static func entries(_ report: MatrixReport) -> [FindingTableEntry] {
        let rows = report.rows.filter { !FindingTableRenderer.collapses($0) }
        return FindingTableRenderer.grouped(rows, groups: report.findings?.groups ?? [])
            .sorted { FindingTableRenderer.precedes($0.lead, $1.lead) }
    }

    /// Suspicious or above: the comment's main table.
    static func leads(_ entry: FindingTableEntry) -> Bool {
        (entry.lead.verdict?.level ?? .neutral) <= .suspicious
    }

    /// RP-9: the level as a word, in A.2's capitals.
    static func levelWord(_ level: VerdictLevel) -> String {
        level.rawValue.uppercased()
    }

    /// The main table, capped (NZ-2), then `… n more`.
    static func leadLines(
        _ shown: [FindingTableEntry], hidden: [FindingTableEntry], shortPath: ShortPather
    ) -> [String] {
        guard !shown.isEmpty else {
            return ["Suspicious or above: none."]
        }
        var lines = MarkdownText.table(
            header: header, rows: shown.map { cells($0, emphasis: true, shortPath: shortPath) }
        )
        if !hidden.isEmpty {
            let rows = hidden.reduce(0) { $0 + $1.rowCount }
            let count = rows == hidden.count ? "" : " (\(rows) rows)"
            lines += ["", "… \(hidden.count) more suspicious-or-above\(count): \(allHint)"]
        }
        return lines
    }

    /// One `<details>` section per level below `suspicious`, each a table capped at the terminal's
    /// NZ-2 cap.
    static func levelSections(_ entries: [FindingTableEntry], shortPath: ShortPather) -> [[String]] {
        VerdictLevel.allCases.filter { $0 > .suspicious }.compactMap { level in
            let atLevel = entries.filter { ($0.lead.verdict?.level ?? .neutral) == level }
            guard !atLevel.isEmpty else {
                return nil
            }
            let rows = atLevel.reduce(0) { $0 + $1.rowCount }
            let shown = atLevel.prefix(FindingTableRenderer.cap)
            var body = MarkdownText.table(
                header: header, rows: shown.map { cells($0, emphasis: false, shortPath: shortPath) }
            )
            let hidden = atLevel.dropFirst(FindingTableRenderer.cap)
            if !hidden.isEmpty {
                body += ["", "… \(hidden.reduce(0) { $0 + $1.rowCount }) more: \(allHint)"]
            }
            let edits = MarkdownEditedTests.lines(Array(shown))
            body += edits.isEmpty ? [] : [""] + edits
            let messages = MarkdownCompilerMessages.lines(Array(shown))
            body += messages.isEmpty ? [] : [""] + messages
            let name = level.rawValue.prefix(1).uppercased() + level.rawValue.dropFirst()
            return MarkdownComment.details(summary: "\(name) (\(rows))", body: body)
        }
    }

    /// The rows that collapse (RP-3): counted, never listed.
    static func collapsedLine(_ report: MatrixReport) -> [String] {
        let collapsed = report.rows.filter(FindingTableRenderer.collapses)
        guard !collapsed.isEmpty else {
            return []
        }
        let held = collapsed.count { $0.verdict?.primary == .u01 }
        let others = collapsed.count - held
        let other = others > 0 ? " and \(others) other neutral" : ""
        return ["\(held) held\(other) rows are not listed: \(allHint)"]
    }

    static let allHint = "\(MarkdownText.code("td-review pr --all")) and the JSON list them"

    /// One table row. `emphasis` (the main table) bolds the finding and, in a row counted in k,
    /// the new code's cells; the words carry the meaning either way (RP-9).
    static func cells(_ entry: FindingTableEntry, emphasis: Bool, shortPath: ShortPather) -> [String] {
        let row = entry.lead
        var test = MarkdownText.code(row.key.description)
        var finding = ""
        if let verdict = row.verdict {
            if case let .group(group, _, shared) = entry {
                test += " +\(group.count - 1) more"
                finding = groupText(
                    group, lead: row, remarks: shared.remarks, emphasis: emphasis, shortPath: shortPath
                )
            } else {
                finding = findingText(verdict, emphasis: emphasis)
            }
        }
        if case .row = entry {
            // ID-4: TD-Review's own template with a count, so prose (NFR-14 covers supplied text).
            let notes = [FindingTableRenderer.repeats(row)].compactMap(\.self) + FindingTableRenderer.rowNotes(row)
            finding = ([finding] + notes.map(MarkdownText.prose))
                .filter { !$0.isEmpty }.joined(separator: " · ")
        }
        let bold = emphasis && row.verdict?.countsInK == true
        return [
            row.verdict.map { levelWord($0.level) } ?? "",
            test,
            row.changeClass.rawValue,
            side(row, arms: [.r00, .r01], bold: false),
            side(row, arms: [.r10, .r11], bold: bold),
            finding,
            whereText(entry, shortPath: shortPath),
        ]
    }

    /// One side's cells that ran, joined by ` / ` (A.2's `PASS / PASS`); `·` or `—` when none did.
    static func side(_ row: MatrixRow, arms: [Arm], bold: Bool) -> String {
        let cells = arms.compactMap { arm in row.cells.first { $0.arm == arm } }
        let ran = cells.filter { ![.notMeaningful, .absent].contains($0.cell.outcome) }
        let labels = (ran.isEmpty ? Array(cells.prefix(1)) : ran).map { armCell in
            let label = outcomeText(armCell.cell.outcome)
            return armCell.fullRunCell.map { "\(label) (full run: \(outcomeText($0.outcome)))" } ?? label
        }
        let text = labels.joined(separator: " / ")
        return bold && !ran.isEmpty ? "**\(text)**" : text
    }

    /// The table's label (`DNC`, not `DNC(unit)`); HARNESS-INCOMPATIBLE's reason names targets, so
    /// that label is a code span (NFR-14).
    static func outcomeText(_ outcome: Outcome) -> String {
        let label = FindingTableRenderer.tableLabel(outcome)
        if case .harnessIncompatible = outcome {
            return MarkdownText.code(label)
        }
        return MarkdownText.prose(label)
    }

    /// The label with its escalation. A gate, H1 or B1 label is its reason, which can quote a
    /// build or a target, and an escalation can name a path, so both are code spans (NFR-14).
    static func labelText(_ finding: Finding, emphasis: Bool) -> String {
        let raised = finding.escalation.map { " (\(MarkdownText.code($0)))" } ?? ""
        guard !finding.rule.isGateType else {
            return MarkdownText.code(finding.label) + raised
        }
        let label = MarkdownText.prose(finding.label)
        return (emphasis ? "**\(label)**" : label) + raised
    }

    /// A.2's finding: the label (bold in the main table) with its escalation, the replacement or
    /// split partner, then the annotations.
    static func findingText(_ verdict: RowVerdict, emphasis: Bool) -> String {
        let primary = verdict.primaryFinding
        var head = labelText(primary, emphasis: emphasis)
        if let replacement = primary.links.replacement.first {
            head += " (replacement: \(MarkdownText.code(replacement.name)))"
        } else if let split = primary.links.split.first {
            head += " (split: \(MarkdownText.code(split.name)))"
        }
        return ([head] + notes(verdict, remarks: primary.remarks)).joined(separator: " · ")
    }

    /// The annotations as prose, and the remarks with their names as code spans (NFR-14).
    private static func notes(_ verdict: RowVerdict, remarks: [FindingRemark]) -> [String] {
        (verdict.shownAnnotations + verdict.primaryFinding.annotations).map(MarkdownText.prose)
            + remarks.map { $0.text(name: MarkdownText.code) }
    }

    /// NZ-1, as the terminal's group text: `U2 ×5 Regression · <hunks> · <annotations>`, or `×n`
    /// and the reason for an Indeterminate group. A message or reason key is a code span.
    static func groupText(
        _ group: FindingGroup, lead: MatrixRow, remarks: [FindingRemark], emphasis: Bool, shortPath: ShortPather
    ) -> String {
        guard let verdict = lead.verdict else {
            return ""
        }
        let primary = verdict.primaryFinding
        guard !primary.rule.isGateType else {
            return "×\(group.count) " + findingText(verdict, emphasis: emphasis)
        }
        let key = switch group.keyKind {
        case "hunks":
            verdict.links.map { MarkdownText.code("\(shortPath($0.hunk.path)):\($0.hunk.lines)") }
                .joined(separator: ", ")

        case "support":
            lead.facts.supportPaths.map { MarkdownText.code(shortPath($0)) }.joined(separator: ", ")

        default:
            MarkdownText.code(group.keyText)
        }
        let raised = primary.escalation.map { " (\(MarkdownText.code($0)))" } ?? ""
        let title = MarkdownText.prose("\(primary.rule.rawValue) ×\(group.count) \(primary.title)")
        let head = (emphasis ? "**\(title)**" : title) + raised + " · " + key
        return ([head] + notes(verdict, remarks: remarks)).joined(separator: " · ")
    }

    /// The entry's places, paths as code spans, then `+n more`.
    static func whereText(_ entry: FindingTableEntry, shortPath: ShortPather) -> String {
        let (shown, more) = entry.places
        let texts = shown.map { place($0, shortPath: shortPath) }
        return texts.joined(separator: ", ") + (more > 0 ? " +\(more) more" : "")
    }

    static func place(_ place: WhereToLook, shortPath: ShortPather) -> String {
        switch place {
        case let .hunk(id, method):
            "\(MarkdownText.code("\(shortPath(id.path)):\(id.lines)")) [\(method.rawValue)]"

        case .diagnosticHunk(let id):
            "\(MarkdownText.code("\(shortPath(id.path)):\(id.lines)")) [diagnostic]"

        case .supportFile(let path):
            "\(MarkdownText.code(shortPath(path))) [support]"

        case .helperFile(let path):
            "\(MarkdownText.code(shortPath(path))) [helper]"

        case .noChangedSymbolReferenced, .diagnosticsNameNoChangedSymbol, .linkageNotBuilt:
            MarkdownText.prose(place.text { $0 })
        }
    }
}
