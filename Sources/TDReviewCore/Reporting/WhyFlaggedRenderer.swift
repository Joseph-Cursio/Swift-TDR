/// FI-6 in the terminal (E136): why each kind of finding in the table was made, and why it may be harmless. A rule
/// gives every row the same reasons, so they stand once below the table and not in each row.
enum WhyFlaggedRenderer {
    static let heading = "Why flagged:"
    /// What the rule table has where a rule gives no reason.
    private static let noReason = "—"

    /// The findings about the whole run come first, as the headline names them above the table.
    static func lines(_ report: MatrixReport, all: Bool) -> [String] {
        let run = (report.findings?.runFindings ?? []).filter { $0.level != .neutral }.map {
            [$0.rule.rawValue, $0.whyFlagged, $0.whyBenign]
        }
        let entries = FindingTableRenderer.shown(report, all: all).entries
        let findings = entries.compactMap(\.lead.verdict?.primaryFinding).filter { finding in
            // A gate's reason is its row's own, and stands in the table.
            finding.level != .neutral && !finding.rule.isGateType
        }
        let rows = findings.map { [name($0), $0.whyFlagged, $0.whyBenign] }
        var seen: Set<[String]> = []
        let reasons = (run + rows).filter { $0[1] != noReason && seen.insert($0).inserted }
        let lines = reasons.flatMap { reason in
            ["  \(reason[0]): \(reason[1])"] + (reason[2] == noReason ? [] : ["    may be harmless: \(reason[2])"])
        }
        return lines.isEmpty ? [] : [heading] + lines
    }

    /// The rule, as its title can have a detail of one row.
    private static func name(_ finding: Finding) -> String {
        finding.rule == .knownFlaky ? finding.title : finding.rule.rawValue
    }
}
