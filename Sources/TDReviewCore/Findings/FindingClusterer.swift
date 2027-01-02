import Foundation

/// NZ-1 (E48): one key per flagged row's primary finding, by precedence: the support files
/// (Support-affected rows); the decisive cell's failure site and normalised message; the linked
/// hunks; the reason (gate, H1, B1). Groups need two members.
public enum FindingClusterer {
    /// The key kinds a group can have (NZ-1, E48), as RP-5's schema lists them.
    public static let keyKinds = ["hunks", "message", "reason", "support"]

    /// NZ-1: the groups of two or more flagged rows sharing a cluster key, sorted.
    public static func groups(_ rows: [MatrixRow], table: RuleTable) -> [FindingGroup] {
        var members: [ClusterKey: [GroupMember]] = [:]
        for row in rows {
            guard let key = key(for: row, table: table) else {
                continue
            }
            members[key, default: []].append(GroupMember(row))
        }
        let groups = members.compactMap { key, keys in
            keys.count < 2 ? nil : FindingGroup(
                id: key.groupID, rule: key.rule, level: key.level, keyKind: key.kind, keyText: key.text, members: keys
            )
        }
        return groups.sorted()
    }

    /// `rows` with each grouped row's group ID set: only a member takes a group, so
    /// another row with its key never inherits it (D2, E119).
    public static func assign(_ groups: [FindingGroup], to rows: [MatrixRow]) -> [MatrixRow] {
        var byMember: [GroupMember: String] = [:]
        for group in groups {
            for member in group.members {
                byMember[member] = group.id
            }
        }
        return rows.map { row in
            var grouped = row
            grouped.verdict?.group = byMember[GroupMember(row)]
            return grouped
        }
    }

    static func key(for row: MatrixRow, table: RuleTable) -> ClusterKey? {
        guard let verdict = row.verdict, verdict.level.isFlagged else {
            return nil
        }
        let finding = verdict.primaryFinding
        let otherTitle = table.spec(finding.rule)?.text.titleBesideUnprovenTest
        let make = { (kind: String, text: String) in
            var key = ClusterKey(rule: finding.rule, level: finding.level, kind: kind, text: text)
            key.title = otherTitle == finding.title ? otherTitle : nil
            return key
        }
        if finding.rule.isGateType {
            return make("reason", reasonKind(finding.reason ?? finding.title))
        }
        if row.changeClass == .supportAffected, !row.facts.supportCauses.isEmpty {
            return make("support", row.facts.supportPaths.joined(separator: ", "))
        }
        // E141: a suite switched off is one act, whatever code its tests name.
        if finding.rule == .x02, row.facts.isSwitchedOff {
            return make("reason", ClassificationTextQuoting.quoted(row.file))
        }
        // E155: so is a target removed.
        if finding.rule == .x06 {
            return make("reason", ClassificationTextQuoting.quoted((row.baseKey ?? row.key).module))
        }
        if let issue = decisiveIssue(row, finding: finding, table: table) {
            return make("message", issue)
        }
        if !verdict.links.isEmpty {
            return make("hunks", verdict.links.map(\.hunk.description).joined(separator: ", "))
        }
        return nil
    }

    /// The decisive cell's site category and normalised first message.
    static func decisiveIssue(_ row: MatrixRow, finding: Finding, table: RuleTable) -> String? {
        let resolved = table.resolved(for: row.changeClass).first { $0.id == finding.rule }
        guard let arm = resolved?.groupArm ?? finding.evidence.first?.arm, let cell = row.cell(arm),
              let issue = cell.issues.first else {
            return nil
        }
        let category: String = switch cell.outcome {
        case .fail(let site): site.rawValue
        case .error: "error"
        case .crash: "crash"
        case .timeout: "timeout"
        case .dncUnit, .dncCollateral, .dncTarget: "diagnostic"
        default: cell.outcome.label
        }
        return "\(category): \(MessageNormaliser.normalise(issue.message))"
    }

    /// A gate reason without its run counts: `R11 FLAKY(2/3)` and `R11 FLAKY(1/3)` group together.
    static func reasonKind(_ reason: String) -> String {
        reason.replacingOccurrences(of: #"\(\d+/\d+\)"#, with: "", options: .regularExpression)
    }
}
