/// The outcome of one test in one run, with its evidence (§6.5, NO-1, NO-2, NO-5).
public struct CellResult: Hashable, Sendable, Codable {
    public var outcome: Outcome
    /// The issues behind a red, declared or XPASS outcome, sorted (NFR-1). Empty for PASS.
    public var issues: [IssueEvidence]
    /// A bounded log for CRASH, TIMEOUT and INFRA cells (NO-2), where the channel has one.
    public var log: String?
    public var provenance: Provenance
    /// What the run of a red or XFAIL cell said about the test's known issues; `nil` when nothing (E127).
    public var knownIssues: KnownIssueRecord?

    public init(
        outcome: Outcome,
        issues: [IssueEvidence] = [],
        log: String? = nil,
        provenance: Provenance = .author,
        knownIssues: KnownIssueRecord? = nil
    ) {
        self.outcome = outcome
        self.issues = issues.sorted(by: IssueEvidence.precedes)
        self.log = log
        self.provenance = provenance
        self.knownIssues = knownIssues
    }

    /// NO-2: the most bytes of log kept on a cell; longer logs keep their tail.
    public static let logLimit = 4_096

    /// `text` cut to its last ``logLimit`` bytes on a character boundary, marked when cut.
    public static func boundedLog(_ text: String) -> String {
        guard text.utf8.count > logLimit else {
            return text
        }
        var tail = Substring(text)
        while tail.utf8.count > logLimit - 16 {
            tail = tail.dropFirst()
        }
        return "[log truncated]\n" + tail
    }
}
