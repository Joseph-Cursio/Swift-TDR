import Foundation

/// RP-2 items 1–5 in the comment (A.2, E56): B1, k in bold, the level counts in capitals, the
/// test-quality block on one line, the run-level findings and TQ-6's lead line.
enum MarkdownHeadline {
    /// The headline paragraph's lines, joined by hard breaks.
    static func lines(_ findings: FindingsReport, baseBroken: String?) -> [String] {
        var lines: [String] = []
        if let baseBroken {
            lines.append("**Base broken (B1):** \(MarkdownText.code(baseBroken)); no change of outcome is counted")
        }
        if let changed = HeadlineRenderer.changedLine(findings) {
            lines.append("**\(MarkdownText.prose(changed))**")
        }
        lines.append(MarkdownText.prose(levelLine(findings)))
        let quality = TestQualityRenderer.lines(findings.testQuality).map { $0.trimmingCharacters(in: .whitespaces) }
        lines.append(MarkdownText.prose(quality.joined(separator: " · ")))
        if !findings.runFindings.isEmpty {
            lines.append(MarkdownText.prose("Run: " + findings.runFindings.map(\.line).joined(separator: " · ")))
        }
        lines.append(MarkdownText.prose(leadLine(findings.lead)))
        return MarkdownText.hardBreaks(lines)
    }

    /// `SUSPICIOUS 3 · NOTE 1 · … · HELD 208; whether they execute the change: unknown` (A.2).
    static func levelLine(_ findings: FindingsReport) -> String {
        var parts = findings.levelCounts.map { "\(MarkdownFindingTable.levelWord($0.level)) \($0.count)" }
        if findings.otherNeutral > 0 {
            parts.append("OTHER NEUTRAL \(findings.otherNeutral)")
        }
        let lossy = findings.heldPassedOrSkipped > 0 ? " (\(findings.heldPassedOrSkipped) passed-or-skipped)" : ""
        parts.append("HELD \(findings.held)\(lossy); whether they execute the change: unknown")
        return parts.joined(separator: " · ")
    }

    /// TQ-6's line with A.2's capital: `Lead: 1 discriminating test (N1) · …: per-test table first`.
    static func leadLine(_ lead: LeadOrder) -> String {
        guard let first = lead.line.first else {
            return lead.line
        }
        return first.uppercased() + lead.line.dropFirst()
    }
}
