/// The findings engine's verdict on one row (FI-1, FI-10, NZ-1).
public struct RowVerdict: Hashable, Sendable, Codable {
    /// Every recorded finding, in FI-1 order.
    public var findings: [Finding]
    /// The primary finding's rule (E37's ceiling can make it the gate finding).
    public var primary: RuleID
    /// WL-1: the hunks the row links to, sorted.
    public var links: [HunkLink]
    /// FI-10 after the gate (E41).
    public var countsInK: Bool
    /// NZ-1: the row's group, when it has one.
    public var group: String?
    /// Row-level annotations, sorted: `unconfirmed (parallel)`, `S4 excluded: …`.
    public var annotations: [String]

    /// FI-10, EX-7: the annotation of every row counted in k until a serial run can confirm it.
    public static let unconfirmed = "unconfirmed (parallel)"

    /// The annotations a row prints. ``unconfirmed`` is on every row counted in k, so it tells no row from another, and
    /// the provenance says it once (E136). The JSON has it on each row.
    var shownAnnotations: [String] {
        annotations.filter { $0 != Self.unconfirmed }
    }

    public init(findings: [Finding], primary: RuleID, links: [HunkLink] = [], countsInK: Bool = false) {
        self.findings = findings.sorted(by: Finding.precedes)
        self.primary = primary
        self.links = links.sorted()
        self.countsInK = countsInK
        group = nil
        annotations = []
    }

    /// The primary finding.
    public var primaryFinding: Finding {
        findings.first { $0.rule == primary } ?? findings[0]
    }

    /// The primary finding's level.
    public var level: VerdictLevel {
        primaryFinding.level
    }

    /// Whether `rule` was recorded.
    public func has(_ rule: RuleID) -> Bool {
        findings.contains { $0.rule == rule }
    }
}
