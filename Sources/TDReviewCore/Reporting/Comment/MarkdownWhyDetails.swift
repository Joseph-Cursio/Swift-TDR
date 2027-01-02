/// FI-6 in the comment (A.2, E56): one `<details>` per entry of the main table, with the primary
/// finding's why flagged, its evidence cells and their runner messages, and why it might be benign.
enum MarkdownWhyDetails {
    /// Runner messages shown per evidence cell, as the terminal's Evidence block.
    static let issueCap = 3

    static func section(_ entry: FindingTableEntry) -> [String] {
        guard let verdict = entry.lead.verdict else {
            return []
        }
        let primary = verdict.primaryFinding
        var lines = ["**Why flagged:** \(MarkdownText.ruleText(primary.whyFlagged))"]
        lines += evidence(primary, row: entry.lead)
        lines.append("**Why this might be benign:** \(MarkdownText.ruleText(primary.whyBenign))")
        return MarkdownComment.details(summary: summary(entry, primary: primary), body: MarkdownText.hardBreaks(lines))
    }

    /// `X1r · Replaced; confirm intent · <code>test</code>: why flagged / why benign`, as HTML.
    static func summary(_ entry: FindingTableEntry, primary: Finding) -> String {
        let count = entry.rowCount > 1 ? " ×\(entry.rowCount)" : ""
        // A gate's reason can quote a build or a target, so it is code, like the test (NFR-14).
        let name = primary.rule.isGateType
            ? "Indeterminate\(count): " + MarkdownText.htmlCode(primary.reason ?? primary.title)
            : MarkdownText.html("\(primary.rule.rawValue)\(count) · \(primary.title)")
        let more = entry.rowCount > 1 ? " +\(entry.rowCount - 1) more" : ""
        let test = MarkdownText.htmlCode(entry.lead.key.description)
        return "\(name) · \(test)\(more): why flagged / why benign"
    }

    /// `Evidence: R00 PASS · R10 FAIL@A`, then each evidence cell's runner messages, places and values (E152).
    static func evidence(_ finding: Finding, row: MatrixRow) -> [String] {
        guard !finding.evidence.isEmpty else {
            return []
        }
        let cells = finding.evidence.map { cell in
            let label = row.outcome(cell.arm).map(MarkdownFindingTable.outcomeText) ?? MarkdownText.code(cell.outcome)
            return "\(cell.arm.rawValue) \(label)"
        }
        var lines = ["Evidence: " + cells.joined(separator: " · ")]
        for cell in finding.evidence {
            guard let shown = row.cells.first(where: { $0.arm == cell.arm })?.cell else { continue }
            lines += shown.issues.prefix(issueCap).flatMap { issue in
                let place = issue.location.map { " at \(MarkdownText.code($0.description))" } ?? ""
                return ["\(cell.arm.rawValue): \(MarkdownText.code(IssueDetailLines.message(issue)))\(place)"]
                    + MatrixRenderer.detailLines(issue, of: shown).map(MarkdownText.code)
            }
        }
        return lines
    }
}
