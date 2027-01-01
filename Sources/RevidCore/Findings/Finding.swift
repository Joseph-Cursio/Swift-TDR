/// One finding on a row (FI-6): rule, level, texts, evidence cells, links and where to look.
public struct Finding: Hashable, Sendable, Codable {
    public var rule: RuleID
    /// After escalation (E46).
    public var level: VerdictLevel
    /// With M2's detail, e.g. "Possibly weakened (looser)".
    public var title: String
    public var whyFlagged: String
    public var whyBenign: String
    /// Sorted by arm.
    public var evidence: [EvidenceCell]
    public var links: FindingLinks
    public var whereToLook: [WhereToLook]
    /// Gate, H1 and B1: why the row cannot be compared, e.g. `R11 FLAKY(2/3)`.
    public var reason: String?
    /// Gate: the rules it stopped, sorted.
    public var stopped: [StoppedRule]
    /// Why the level was raised, when it was.
    public var escalation: String?
    /// Sorted.
    public var annotations: [String]
    /// E140: what it says of other declarations, sorted. They follow the ``annotations``.
    public var remarks: [FindingRemark]

    public init(rule: RuleID, level: VerdictLevel, title: String, whyFlagged: String, whyBenign: String) {
        self.rule = rule
        self.level = level
        self.title = title
        self.whyFlagged = whyFlagged
        self.whyBenign = whyBenign
        evidence = []
        links = FindingLinks()
        whereToLook = []
        reason = nil
        stopped = []
        escalation = nil
        annotations = []
        remarks = []
    }

    /// FI-1 order: the higher level first, then the lower rule ID.
    public static func precedes(_ lhs: Self, _ rhs: Self) -> Bool {
        lhs.level != rhs.level ? lhs.level < rhs.level : lhs.rule < rhs.rule
    }

    /// The FINDING column: `<ID> <title>`, the reason alone for gate, H1 and B1 (A.1), or the
    /// title alone for CF-2's known-flaky note.
    public var label: String {
        if rule.isGateType, let reason {
            return reason
        }
        if rule == .knownFlaky {
            return title
        }
        return "\(rule.rawValue) \(title)"
    }

    /// The long form of an Indeterminate finding: `Indeterminate: R01 FLAKY(2/3)` (FI-2).
    public var longLabel: String {
        rule.isGateType ? "Indeterminate: \(reason ?? title)" : label
    }
}
