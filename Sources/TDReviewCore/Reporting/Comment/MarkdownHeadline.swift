import Foundation

/// RP-2 items 1–5 in the comment (A.2, E56): B1, E100's failed head build, that nothing was compared (E153), k in
/// bold, the level counts in capitals, E126's tests that fail on the new code, E128's tests that the known-flaky
/// list quiets, E129's deleted and silenced tests, E125's changed test support, the test-quality block on one line, the
/// run-level findings and TQ-6's lead line.
enum MarkdownHeadline {
    /// The headline paragraph's lines, joined by hard breaks.
    static func lines(_ findings: FindingsReport, baseBroken: String?) -> [String] {
        var lines: [String] = []
        if let baseBroken {
            lines.append("**Base broken (B1):** \(MarkdownText.code(baseBroken)); no change of outcome is counted")
        }
        lines += headBrokenLines(findings.headBroken) + nothingComparedLines(findings.nothingCompared)
        if let changed = HeadlineRenderer.changedLine(findings) {
            lines.append("**\(MarkdownText.prose(changed))**")
        }
        lines.append(MarkdownText.prose(levelLine(findings)))
        if let failures = HeadFailuresRenderer.line(findings.headFailures, name: MarkdownText.code) {
            lines.append(failures)
        }
        if let quieted = KnownFlakyRenderer.line(findings.knownFlaky, name: MarkdownText.code) {
            lines.append(quieted)
        }
        if let removed = RemovedTestsRenderer.line(findings.removedTests, name: MarkdownText.code) {
            lines.append(removed)
        }
        if let support = SupportFilesRenderer.line(findings.supportFiles, name: MarkdownText.code) {
            lines.append(support)
        }
        let quality = TestQualityRenderer.lines(findings.testQuality).map { $0.trimmingCharacters(in: .whitespaces) }
        lines.append(MarkdownText.prose(quality.joined(separator: " · ")))
        if !findings.runFindings.isEmpty {
            lines.append(MarkdownText.prose("Run: " + findings.runFindings.map(\.line).joined(separator: " · ")))
        }
        lines.append(MarkdownText.prose(leadLine(findings.lead)))
        return MarkdownText.hardBreaks(lines)
    }

    /// E100's head line: the bold label is built from arm names only; the status detail and the
    /// diagnostic are repository text, so they reach the comment only as code (NFR-14).
    static func headBrokenLines(_ failure: HeadBuildFailure?) -> [String] {
        guard let failure else {
            return []
        }
        let line = "**\(MarkdownText.prose(failure.label)):** \(MarkdownText.code(failure.detail)); "
            + "no change of outcome is counted"
        return [line] + (failure.diagnosticLine.map { [MarkdownText.code($0)] } ?? [])
    }

    /// E153's line: the details can quote the repository, so they are code (NFR-14).
    static func nothingComparedLines(_ nothing: NothingCompared?) -> [String] {
        guard let nothing else {
            return []
        }
        let reasons = nothing.reasons.map { reason in
            reason.statement + (reason.detail.map { " (\(MarkdownText.code($0)))" } ?? "")
        }
        return ["**\(NothingCompared.label):** " + reasons.joined(separator: "; ")]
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
