/// TQ-6 (E52): the per-test table leads only when a new or modified test discriminates (TQ-1's
/// discriminate bucket: N1, N6, M3, M5, M10) or a row counts in FI-10's k; otherwise the hunk view
/// leads. Either way the report states the condition that decided it: B1, since E100 a failed head
/// build, or since E153 that nothing was compared, when no change of outcome is counted.
public struct LeadOrder: Hashable, Sendable, Codable {
    private enum CodingKeys: String, CodingKey {
        case view, discriminating, discriminatingRules, flipped, flippedRules, baseBroken, headBroken
        case nothingCompared
    }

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
    /// E100: R11's own build failed, so no change of outcome is counted.
    public var headBroken: Bool
    /// E153: no test could be compared.
    public var nothingCompared: Bool

    /// TQ-6 over `rows` after the findings engine.
    public init(rows: [MatrixRow], baseBroken: Bool, headBroken: Bool = false, nothingCompared: Bool = false) {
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
        self.headBroken = headBroken
        self.nothingCompared = nothingCompared
        view = discriminating + flipped > 0 ? .table : .hunks
    }

    /// E100, E153: a lead stored before `headBroken` or `nothingCompared` existed reads `false`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        view = try container.decode(LeadView.self, forKey: .view)
        discriminating = try container.decode(Int.self, forKey: .discriminating)
        discriminatingRules = try container.decode([RuleID].self, forKey: .discriminatingRules)
        flipped = try container.decode(Int.self, forKey: .flipped)
        flippedRules = try container.decode([RuleID].self, forKey: .flippedRules)
        baseBroken = try container.decode(Bool.self, forKey: .baseBroken)
        headBroken = try container.decodeIfPresent(Bool.self, forKey: .headBroken) ?? false
        nothingCompared = try container.decodeIfPresent(Bool.self, forKey: .nothingCompared) ?? false
    }

    /// TQ-6's line: `lead: 1 discriminating test (N1) · 2 flipped (X1r, U2): per-test table first`.
    public var line: String {
        guard view == .table else {
            return "lead: \(hunksReason): hunk view first"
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

    /// Why the hunk view leads: B1's reason wins, then E100's failed head build, then E153's.
    private var hunksReason: String {
        if baseBroken {
            return "base broken (B1), no change of outcome counted"
        }
        if headBroken {
            return "head build failed, no change of outcome counted"
        }
        if nothingCompared {
            return "nothing was compared"
        }
        return "no discriminating or flipped tests"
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
