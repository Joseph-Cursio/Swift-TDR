import Foundation

/// RP-5 (E53): the JSON document `td-review pr --format json` writes, published as
/// `docs/schema/td-review-pr.schema.json`. It holds the header, the headline, TQ-6's lead decision,
/// TQ-1's block, the run-level findings, NZ-1's groups, every row with its cells, evidence and
/// findings, the hunks with their evidence items, and the changed paths; and, when the run was
/// timed, NFR-1's separate timing block (E94). Breaking changes bump the major version; additions
/// bump the minor. 1.4 adds E100's `headline.head_broken` and `lead.head_broken`; since then a missing
/// `headline.changed` has two causes, B1 or a failed head build, a change of meaning E53's list of
/// breaking changes does not cover. 1.5 adds E106's `folded-helper` row flag.
/// 1.6 adds the where-to-look kind `helper-file` (E106). 1.7 adds the rules U10, N6 and N7 (E127).
/// 1.8 adds the rule S5 (E133). 1.9 adds a row's `line` and its facts' `reasons` (E143).
/// 1.10 adds the rule S6 (E144). 1.11 adds a repair round's `left_out` (E145). 1.12 adds the support cause
/// `imports` (E146). 1.13 adds `headline.nothing_compared` and `lead.nothing_compared` (E153), a third cause
/// of a missing `headline.changed`. 1.14 adds the rule X6 (E155); `headline.removed_target_rows` counts its rows now.
public struct PRReportDocument: Hashable, Sendable, Encodable {
    /// The schema version this document follows.
    public static let currentSchemaVersion = "1.14"

    public var schemaVersion: String
    public var header: Header
    public var headline: Headline
    /// TQ-6; absent when the findings engine did not run.
    public var lead: LeadOrder?
    /// TQ-1; absent when the findings engine did not run.
    public var testQuality: TestQualityBlock?
    public var runFindings: [RunFinding]
    /// NZ-1: members are listed by key; each member row names its group.
    public var groups: [Group]
    /// Every row, sorted by key (NFR-1).
    public var rows: [Row]
    public var hunks: [Hunk]
    public var changedPaths: [ChangedPath]
    /// NFR-1, NFR-15, SM-8 (E94): the run's timing, the one part that differs between two runs of the
    /// same commits; absent when nothing was measured.
    public var timing: Timing?

    public init(_ report: MatrixReport) {
        schemaVersion = Self.currentSchemaVersion
        header = Header(report)
        headline = Headline(report)
        lead = report.findings?.lead
        testQuality = report.findings?.testQuality
        runFindings = report.findings?.runFindings ?? []
        groups = (report.findings?.groups ?? []).map(Group.init)
        rows = report.rows.sorted { $0.key < $1.key }.map(Row.init)
        hunks = report.findings == nil ? [] : HunkView.entries(report, all: true).entries.map(Hunk.init)
        changedPaths = report.changedPaths
        timing = report.timing.map(Timing.init)
    }

    /// The document as JSON (E53's encoding).
    public func json() throws -> Data {
        try DocumentEncoding.encoder().encode(self)
    }
}
