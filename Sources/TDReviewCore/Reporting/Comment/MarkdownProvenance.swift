/// RP-1 in the comment (A.2, E56): the terminal's provenance block in a collapsed fenced block,
/// then A.2's one-line `<sub>` footer.
enum MarkdownProvenance {
    static func blocks(_ report: MatrixReport) -> [[String]] {
        var lines = MatrixRenderer.provenance(report)
        if let findings = report.findings {
            lines += FindingsProvenance.lines(findings, linkage: report.linkage).map { "  · \($0)" }
        }
        let body = MarkdownText.fenced(lines.map(unindented))
        return [MarkdownComment.details(summary: "Provenance", body: body), [footer(report)]]
    }

    /// `base <sha> → head <sha> · td-review … · tier 2 · …`: the versions, the protocol and where the
    /// full report is.
    static func footer(_ report: MatrixReport) -> String {
        let header = report.header
        var parts = [
            "base \(MarkdownText.code(header.base)) → head \(MarkdownText.code(header.head))",
            MarkdownText.prose(header.versionLine),
            "tier \(report.tier.rawValue)",
            repetition(report.repetition),
            "\(report.controls.count) pinned controls (EX-11)",
        ]
        if report.findings != nil {
            parts.append("every rule unmeasured (NZ-4)")
        }
        parts.append("evidence does not hold against code attacking the harness (NFR-11)")
        parts.append("full report: \(MarkdownText.code("td-review pr --format json"))")
        return "<sub>" + parts.joined(separator: " · ") + "</sub>"
    }

    /// EX-5's protocol in a phrase.
    static func repetition(_ repetition: RepetitionProtocol) -> String {
        guard max(repetition.runs, repetition.hybridRuns) > 1 else {
            return "no reruns (FLAKY cannot be read)"
        }
        let hybrid = repetition.hybridRuns == repetition.runs ? "" : " (hybrid cells ×\(repetition.hybridRuns))"
        return "flips run ×\(repetition.runs)\(hybrid), each in a fresh process"
    }

    /// The terminal indents the block by two spaces under its heading; the fence needs none.
    static func unindented(_ line: String) -> String {
        line.hasPrefix("  ") ? String(line.dropFirst(2)) : line
    }
}
