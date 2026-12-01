/// TQ-6 (E52): the per-test table leads only when a new or modified test discriminates (TQ-1's
/// discriminate bucket: N1, M3, M5, M10) or a row counts in FI-10's k; otherwise the hunk view
/// leads. Either way the report states the condition that decided it.
public struct LeadOrder: Hashable, Sendable, Codable {
    public var view: LeadView
    /// New or modified rows in TQ-1's discriminate bucket.
    public var discriminating: Int
    /// Their bucketed rules, distinct, in table order.
    public var discriminatingRules: [RuleID]
    /// Rows in k that are not discriminating.
    public var flipped: Int
    /// Their primary rules, distinct, in table order; a gated row's is ``RuleID/gate`` (printed
    /// "gated", as TQ-1 prints it).
    public var flippedRules: [RuleID]
    /// B1: no change of outcome is counted.
    public var baseBroken: Bool

    /// TQ-6 over `rows` after the findings engine.
    public init(rows: [MatrixRow], baseBroken: Bool) {
        let ordered = rows.sorted(by: FindingTableRenderer.precedes)
        var discriminatingRows: [(MatrixRow, RuleID)] = []
        var flippedRows: [(MatrixRow, RuleID)] = []
        for row in ordered {
            guard let verdict = row.verdict else {
                continue
            }
            if let rule = Self.discriminatingRule(row) {
                discriminatingRows.append((row, rule))
            } else if verdict.countsInK {
                flippedRows.append((row, verdict.primary))
            }
        }
        discriminating = discriminatingRows.count
        discriminatingRules = Self.distinct(discriminatingRows.map(\.1))
        flipped = flippedRows.count
        flippedRules = Self.distinct(flippedRows.map(\.1))
        self.baseBroken = baseBroken
        view = discriminating + flipped > 0 ? .table : .hunks
    }

    /// TQ-6's line: `lead: 1 discriminating test (N1) · 2 flipped (X1r, U2): per-test table first`.
    public var line: String {
        guard view == .table else {
            let reason = baseBroken
                ? "base broken (B1), no change of outcome counted" : "no discriminating or flipped tests"
            return "lead: \(reason): hunk view first"
        }
        var parts: [String] = []
        if discriminating > 0 {
            let noun = discriminating == 1 ? "test" : "tests"
            parts.append("\(discriminating) discriminating \(noun) (\(Self.list(discriminatingRules)))")
        }
        if flipped > 0 {
            parts.append("\(flipped) flipped (\(Self.list(flippedRules)))")
        }
        return "lead: " + parts.joined(separator: " · ") + ": per-test table first"
    }

    /// TQ-1's bucketed rule when a new or modified `row` lands in the discriminate bucket.
    static func discriminatingRule(_ row: MatrixRow) -> RuleID? {
        guard CrossRowAnalysis.isNewOrModified(row), let (rule, bucket) = TestQualityCounter.bucketed(row),
              bucket == .discriminate else {
            return nil
        }
        return rule
    }

    private static func distinct(_ rules: [RuleID]) -> [RuleID] {
        var seen: Set<RuleID> = []
        return rules.filter { seen.insert($0).inserted }
    }

    private static func list(_ rules: [RuleID]) -> String {
        rules.map { $0 == .gate ? "gated" : $0.rawValue }.joined(separator: ", ")
    }
}
