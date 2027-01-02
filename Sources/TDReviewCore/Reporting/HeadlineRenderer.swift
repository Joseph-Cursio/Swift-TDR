/// RP-2 items 1–5 after the findings engine (FI-10, E41, E49): B1, E100's failed head build, that nothing was compared
/// (E153), k with its breakdown by level, the level counts with held, E126's tests that fail on the new code, E128's
/// tests that the known-flaky list quiets, E129's deleted and silenced tests, E125's changed test support, the
/// test-quality block, the run-level findings and TQ-6's lead line.
public enum HeadlineRenderer {
    /// RP-2: the headline lines, B1 first when the base is broken, then the head line when R11's own
    /// build failed (E100, read from ``FindingsReport/headBroken``).
    public static func lines(_ findings: FindingsReport, baseBroken: String?) -> [String] {
        var lines: [String] = []
        if let baseBroken {
            lines.append("Base broken (B1): \(baseBroken); no change of outcome is counted")
        }
        lines += headBrokenLines(findings.headBroken) + nothingComparedLines(findings.nothingCompared)
        if let changed = changedLine(findings) {
            lines.append(changed)
        }
        lines.append(levelLine(findings))
        if let failures = HeadFailuresRenderer.line(findings.headFailures, name: ClassificationTextQuoting.quoted) {
            lines.append(failures)
        }
        if let quieted = KnownFlakyRenderer.line(findings.knownFlaky, name: ClassificationTextQuoting.quoted) {
            lines.append(quieted)
        }
        if let removed = RemovedTestsRenderer.line(findings.removedTests, name: ClassificationTextQuoting.quoted) {
            lines.append(removed)
        }
        if let support = SupportFilesRenderer.line(findings.supportFiles, name: ClassificationTextQuoting.quoted) {
            lines.append(support)
        }
        lines += TestQualityRenderer.lines(findings.testQuality)
        if !findings.runFindings.isEmpty {
            lines.append("Run: " + findings.runFindings.map(\.line).joined(separator: " · "))
        }
        lines.append(findings.lead.line)
        return lines
    }

    /// E100: the head line after B1, then the deciding diagnostic indented on a line of its own when
    /// there is one. RP-2 has no item for it, so it sits after item 1. Nothing when the head built.
    static func headBrokenLines(_ failure: HeadBuildFailure?) -> [String] {
        guard let failure else {
            return []
        }
        return [failure.line] + (failure.diagnosticLine.map { ["  \($0)"] } ?? [])
    }

    /// E153: in the place of k, that nothing was compared, and why.
    static func nothingComparedLines(_ nothing: NothingCompared?) -> [String] {
        nothing.map { [ClassificationTextQuoting.quotedLine($0.line)] } ?? []
    }

    /// FI-10's k with its breakdown by level; `nil` under B1, a failed head build (E100) or E153.
    static func changedLine(_ findings: FindingsReport) -> String? {
        guard let changed = findings.changed else {
            return nil
        }
        let levels = findings.changedByLevel.isEmpty ? "" : " (\(counts(findings.changedByLevel)))"
        return "\(changed) of \(findings.total) tests change outcome between old and new code\(levels)."
    }

    /// `3 suspicious · 1 note · … · held: 208; whether they execute the change: unknown`.
    static func levelLine(_ findings: FindingsReport) -> String {
        var parts = findings.levelCounts.map { "\($0.count) \($0.level.rawValue)" }
        if findings.otherNeutral > 0 {
            parts.append("\(findings.otherNeutral) other neutral")
        }
        let lossy = findings.heldPassedOrSkipped > 0 ? " (\(findings.heldPassedOrSkipped) passed-or-skipped)" : ""
        parts.append("held: \(findings.held)\(lossy); whether they execute the change: unknown")
        return parts.joined(separator: " · ")
    }

    /// `2 suspicious · 1 expected`.
    static func counts(_ counts: [LevelCount]) -> String {
        counts.map { "\($0.count) \($0.level.rawValue)" }.joined(separator: " · ")
    }
}
