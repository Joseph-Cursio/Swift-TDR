/// RP-4's Markdown PR comment (A.2, E56): the headline, then the findings table and the hunk view in
/// TQ-6's order, the lower levels in `<details>`, and the provenance footer (RP-1, RP-2); then, when
/// the run was timed, NFR-1's separate timing block in `<details>` (E94).
public enum MarkdownComment {
    /// The comment's first line.
    public static let heading = "### TD-Review"

    /// The comment for `report`: GitHub-flavoured Markdown, ending in a newline.
    public static func render(_ report: MatrixReport) -> String {
        var blocks: [[String]] = [[headingLine(report.header)]]
        // E134: branch names are in backticks and have none of their own, so they come out as code (NFR-14).
        blocks += report.baseWarnings.map { ["**Warning:** \(MarkdownText.ruleText($0))"] }
        if let findings = report.findings {
            blocks.append(MarkdownHeadline.lines(findings, baseBroken: report.headline.baseBroken))
            blocks += findingsBlocks(report, findings: findings)
        } else {
            // E100: the head line's detail and diagnostic are repository text, so they bypass prose (NFR-14).
            let headline = MatrixRenderer.baseBrokenLines(report.headline).map(MarkdownText.prose)
                + MarkdownHeadline.headBrokenLines(report.headline.headBroken)
                + MarkdownHeadline.nothingComparedLines(report.headline.nothingCompared)
                + MatrixRenderer.countLines(report.headline).map(MarkdownText.prose)
            blocks.append(MarkdownText.hardBreaks(headline))
        }
        if !report.warnings.isEmpty {
            blocks.append(["**Warnings**"])
            // D24, E99: the IN-6 warning shortened as in the terminal; the paths stay in code (NFR-14).
            blocks.append(MarkdownText.fenced(MatrixRenderer.shownWarnings(report)))
        }
        blocks += legend(report)
        blocks += MarkdownProvenance.blocks(report)
        // NFR-1 (E94): the timing block comes last, so everything above it is byte-identical across runs.
        if let timing = report.timing {
            let body = MarkdownText.fenced(TimingRenderer.lines(timing).map(MarkdownProvenance.unindented))
            blocks.append(details(summary: "Timing", body: body))
        }
        return blocks.filter { !$0.isEmpty }.map { $0.joined(separator: "\n") }.joined(separator: "\n\n") + "\n"
    }

    /// `### TD-Review: 3f1c2ab → 7a44e10`.
    static func headingLine(_ header: ClassificationHeader) -> String {
        "\(heading): \(MarkdownText.code(header.base)) → \(MarkdownText.code(header.head))"
    }

    /// TQ-6: the leading section open and first; the hunk view collapsed when the table leads.
    static func findingsBlocks(_ report: MatrixReport, findings: FindingsReport) -> [[String]] {
        let paths = FindingTableRenderer.placePaths(report)
        let shortPath: ShortPather = { ShortPath.of($0, among: paths) }
        let entries = MarkdownFindingTable.entries(report)
        let leading = entries.filter(MarkdownFindingTable.leads)
        let shown = Array(leading.prefix(MarkdownFindingTable.cap))
        let table = [
            MarkdownFindingTable.leadLines(
                shown, hidden: Array(leading.dropFirst(MarkdownFindingTable.cap)), shortPath: shortPath
            ),
            MarkdownEditedTests.lines(shown),
        ] + shown.map(MarkdownWhyDetails.section)
        let hunksLead = findings.lead.view == .hunks
        let hunks = hunkView(report, open: hunksLead)
        var blocks = hunksLead ? hunks + table : table + hunks
        blocks += MarkdownFindingTable.levelSections(
            entries.filter { !MarkdownFindingTable.leads($0) }, shortPath: shortPath
        )
        blocks.append(MarkdownFindingTable.collapsedLine(report))
        return blocks
    }

    /// E136: what the labels mean, collapsed: one list entry per kind.
    static func legend(_ report: MatrixReport) -> [[String]] {
        let topics = ReportLegend.topics(report, entries: MarkdownFindingTable.entries(report))
        guard !topics.isEmpty else {
            return []
        }
        let lines = topics.map { topic in
            let items = topic.items.map { "\(MarkdownText.code($0.label)) \(MarkdownText.prose($0.meaning))" }
            return "- \(topic.name): " + items.joined(separator: "; ")
        }
        return [details(summary: "How to read this", body: lines)]
    }

    /// WL-4's hunk view (E51) as the terminal prints it, in a fenced block: open under a bold
    /// title when it leads, else in `<details>`.
    static func hunkView(_ report: MatrixReport, open: Bool) -> [[String]] {
        let lines = Array(HunkViewRenderer.lines(report, all: false).dropFirst())
        guard !lines.isEmpty else {
            return []
        }
        let count = report.linkage?.hunks.count ?? 0
        let title = report.linkage?.state == .built && count > 0
            ? "Where to look (\(count) \(count == 1 ? "hunk" : "hunks"))"
            : "Where to look"
        let body = MarkdownText.fenced(lines)
        return open ? [["**\(title)**"], body] : [details(summary: title, body: body)]
    }

    /// A collapsed section: `summary` is HTML (escape user text with ``MarkdownText/html(_:)``);
    /// the blank lines let GitHub render `body` as Markdown.
    static func details(summary: String, body: [String]) -> [String] {
        ["<details><summary>\(summary)</summary>", ""] + body + ["", "</details>"]
    }
}
