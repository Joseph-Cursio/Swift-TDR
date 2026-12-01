/// RP-2 items 1–5 after the findings engine (FI-10, E41, E49): B1, k with its breakdown by
/// level, the level counts with held, the test-quality block, the run-level findings and TQ-6's
/// lead line.
public enum HeadlineRenderer {
    /// RP-2: the headline lines, B1 first when the base is broken.
    public static func lines(_ findings: FindingsReport, baseBroken: String?) -> [String] {
        var lines: [String] = []
        if let baseBroken {
            lines.append("Base broken (B1): \(baseBroken); no change of outcome is counted")
        }
        if let changed = changedLine(findings) {
            lines.append(changed)
        }
        lines.append(levelLine(findings))
        lines += TestQualityRenderer.lines(findings.testQuality)
        if !findings.runFindings.isEmpty {
            lines.append("Run: " + findings.runFindings.map(\.line).joined(separator: " · "))
        }
        lines.append(findings.lead.line)
        return lines
    }

    /// FI-10's k with its breakdown by level; `nil` under B1.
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
