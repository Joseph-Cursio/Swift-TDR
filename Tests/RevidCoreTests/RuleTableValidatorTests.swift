import Foundation
@testable import RevidCore
import Testing

/// FI-4, FI-6, FI-9, E34: a broken table never loads; texts and lists agree with the PRD.
@Suite("Rules: table validation")
struct RuleTableValidatorTests {
    static let specs = RuleTable.standardSpecs

    static func replacing(_ id: RuleID, _ change: (inout RuleSpec) -> Void) -> [RuleSpec] {
        specs.map { spec in
            var copy = spec
            if spec.id == id { change(&copy) }
            return copy
        }
    }

    @Test("The standard table validates")
    func standard() throws {
        _ = try RuleTable.standard()
    }

    @Test("FI-4: a level outside the closed list, pending included, does not parse")
    func levels() throws {
        #expect(try LevelSpelling.parse("suspicious") == .suspicious)
        #expect(throws: RuleTableError.self) { try LevelSpelling.parse("severe") }
        #expect(throws: RuleTableError.self) { try LevelSpelling.parse("pending") }
    }

    /// Each broken table, the invariant it breaks, and a fragment of the message that names it.
    static let broken: [BrokenRuleTable] = [
        BrokenRuleTable("a missing rule", specs.filter { $0.id != .u05 }, "specs must cover every §7.7 rule"),
        BrokenRuleTable("a duplicate rule", specs + [specs[0]], "more than one spec"),
        BrokenRuleTable("an empty text", replacing(.u02) { $0.text.whyBenign = "" }, "U2 has an empty text"),
        BrokenRuleTable(
            "a deny-listed phrase", replacing(.u02) { $0.text.whyBenign = "looks good" },
            "deny-listed phrase 'looks good'"
        ),
        BrokenRuleTable(
            "a rule naming XFAIL outside §6.5's list",
            replacing(.u02) { $0.pattern = .cells(CellConstraint(.old, .pass), CellConstraint(.new, .xfail)) },
            "must be exactly U6, U9, U10, N5, N6, N7, X5 (§6.5)"
        ),
        BrokenRuleTable(
            "a rule that leaves known issues to no other rule", replacing(.u02) { $0.knownIssueAsPass = false },
            "must be exactly U1, N1, N1i, N2, N7 (E127)"
        ),
        BrokenRuleTable(
            "a rule naming D outside §7.7's list",
            replacing(.u02) { $0.pattern = .cells(CellConstraint(.old, .pass), CellConstraint(.new, .dnc)) },
            "must be exactly U8, N2, N7, M6, M7, M8, M10, M11, X3 (§7.7)"
        ),
        BrokenRuleTable(
            "a discriminator reading a cross-row fact", replacing(.n01) { $0.facts = [.replacement(true)] },
            "N1 is a discriminator and must read no cross-row fact (E46)"
        ),
        BrokenRuleTable(
            "an escalation that is not more severe",
            replacing(.x02) { $0 = $0.escalating(.testOnlyPR, to: .neutral) },
            "X2 escalates to a level that is not more severe"
        ),
        BrokenRuleTable(
            "a capability map that differs from §11.2", replacing(.u06) { $0.requires = [] },
            "rules requiring reports-skipped must be"
        ),
        BrokenRuleTable(
            "a bucket outside TQ-1's lists", replacing(.n03) { $0.bucket = .discriminate }, "N3 is not in TQ-1's list"
        ),
        BrokenRuleTable(
            "a new-row rule with no bucket", replacing(.n03) { $0.bucket = nil }, "N3 applies to new or modified rows"
        ),
        BrokenRuleTable(
            "an edit kind outside M1, M2, M2s", replacing(.m04) { $0.facts = [.edit([.structural])] },
            "only M1, M2 and M2s read the edit kind"
        ),
        BrokenRuleTable(
            "a slot the class does not read",
            replacing(.n04) { $0.pattern = .cells(CellConstraint(.arm(.r10), .red)) },
            "N4 names a cell new rows do not read"
        ),
        BrokenRuleTable(
            "a rule other than H1 naming HARNESS-INCOMPATIBLE or INFRA",
            replacing(.u02) {
                $0.pattern = .cells(CellConstraint(.old, .pass), CellConstraint(.new, .harnessOrInfra))
            },
            "only H1 may name HARNESS-INCOMPATIBLE or INFRA"
        ),
        BrokenRuleTable(
            "a rule other than U7 naming XPASS",
            replacing(.u02) { $0.pattern = .cells(CellConstraint(.old, .pass), CellConstraint(.new, .xpass)) },
            "only U7 may name XPASS"
        ),
    ]

    @Test("Each broken invariant throws, naming that invariant", arguments: broken)
    func brokenTables(_ broken: BrokenRuleTable) {
        let error = #expect(throws: RuleTableError.self) { try RuleTable.validated(broken.specs) }
        #expect(error?.message.contains(broken.message) == true, "\(error?.message ?? "no error")")
    }

    /// §7.7's table rows, `| ID | … |`, with bold markers removed.
    static func prdRows() throws -> [String: String] {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "docs/TDR PRD v1.0.md")
        let text = try String(contentsOf: url, encoding: .utf8)
        let section = text.components(separatedBy: "### 7.7 Rule table")[1].components(separatedBy: "### 7.8")[0]
        var rows: [String: String] = [:]
        for line in section.split(separator: "\n") where line.hasPrefix("| ") {
            let id = line.dropFirst(2).prefix { $0 != " " }
            rows[String(id)] = line.replacingOccurrences(of: "**", with: "")
        }
        return rows
    }

    @Test("E34: every rule's ID, title and texts appear in its §7.7 row")
    func catalogue() throws {
        let rows = try Self.prdRows()
        let ids = Set(rows.keys.filter { RuleID(rawValue: $0) != nil })
        #expect(ids == Set(RuleID.tableRules.map(\.rawValue)))
        for spec in Self.specs {
            let row = try #require(rows[spec.id.rawValue], "\(spec.id.rawValue) has no §7.7 row")
            for text in [spec.text.title, spec.text.whyFlagged, spec.text.whyBenign] where text != "—" {
                #expect(row.contains(text), "\(spec.id.rawValue): '\(text)' is not in its §7.7 row")
            }
        }
    }

    @Test("§7.7's Level column: each rule's level exactly, and the escalation's level where it has one")
    func levelColumn() throws {
        let rows = try Self.prdRows()
        for spec in Self.specs {
            let id = spec.id.rawValue
            let row = try #require(rows[id], "\(id) has no §7.7 row")
            let columns = row.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            let parts = columns[3].components(separatedBy: "; ")
            if spec.pendingInCommitReview {
                #expect(parts[0] == "\(spec.level.rawValue) (PR) / pending (commit)", "\(id): \(columns[3])")
            } else {
                let base = parts[0].replacingOccurrences(of: " (annotation)", with: "")
                #expect(base == spec.level.rawValue, "\(id): \(columns[3]) vs \(spec.level.rawValue)")
            }
            if parts.count > 1 {
                let raised = parts[1].split(separator: " ").first.map(String.init)
                #expect(raised == spec.escalation?.level.rawValue, "\(id): \(columns[3])")
            } else {
                #expect(spec.escalation == nil, "\(id) escalates, but §7.7 gives one level")
            }
        }
    }
}
