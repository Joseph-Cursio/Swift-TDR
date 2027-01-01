/// E153: no test could be compared, as its run on the old code, on the new code or on both gave no result that can be
/// read (INFRA): a submodule is missing, a workspace couldn't be written, or the output doesn't say which test a result
/// is of. The report says so first, and gives no count of changed tests: "0 of n" would read as good news.
public struct NothingCompared: Hashable, Sendable, Codable {
    /// Why one of the two revisions, or both for the same reason, gave no result.
    public struct Reason: Hashable, Sendable, Codable {
        /// The old code, the new code, or both.
        public var revisions: [Revision]
        /// Whether its tests ran, and only what they gave is of no use.
        public var ran: Bool
        /// What the arm or the cells say: it can quote the repository's text.
        public var detail: String?

        /// `neither the old nor the new code could be run`, without the detail.
        public var statement: String {
            guard let only = revisions.first, revisions.count == 1 else {
                return ran
                    ? "the tests gave no result that can be compared, on the old code or on the new"
                    : "neither the old nor the new code could be run"
            }
            let code = only == .base ? "the old code" : "the new code"
            return ran ? "the tests gave no result on \(code) that can be compared" : "\(code) could not be run"
        }
    }

    /// The line's first words.
    public static let label = "Nothing was compared"

    public var reasons: [Reason]

    /// `nil` unless every pair of cells that FI-10 would compare has one that reads INFRA. Where the tier has no pair
    /// for any row, as tier 0 for new and edited tests, a revision that couldn't be run decides.
    public init?(rows: [MatrixRow], arms: [ArmResult], tier: Tier) {
        let unread = rows.flatMap { row in
            ComparisonPairs.pairs(for: row.changeClass, tier: tier).map { Self.unread($0, of: row) }
        }
        guard unread.allSatisfy({ !$0.isEmpty }) else {
            return nil
        }
        let found = [Revision.base, .head].compactMap { revision in
            unread.isEmpty ? Self.reason(revision, arms: arms) : Self.reason(
                revision, cells: unread.joined().filter { $0.arm.production == revision }, arms: arms
            )
        }
        guard !found.isEmpty else {
            return nil
        }
        if let first = found.first, found.allSatisfy({ $0.ran == first.ran && $0.detail == first.detail }) {
            reasons = [Reason(revisions: found.flatMap(\.revisions), ran: first.ran, detail: first.detail)]
        } else {
            reasons = found
        }
    }

    /// The line of the terminal's report and of the JSON: `Nothing was compared: the old code could not be run (why)`.
    public var line: String {
        "\(Self.label): " + reasons
            .map { reason in reason.statement + (reason.detail.map { " (\($0))" } ?? "") }
            .joined(separator: "; ")
    }

    /// The cells of `pair` that read INFRA, each with what it says.
    private static func unread(_ pair: ArmPair, of row: MatrixRow) -> [(arm: Arm, detail: String?)] {
        [pair.old, pair.new].compactMap { arm in
            if case .infra(let raw) = row.outcome(arm) { (arm, raw) } else { nil }
        }
    }

    private static func isInfra(_ outcome: Outcome) -> Bool {
        if case .infra = outcome { true } else { false }
    }

    private static func reason(
        _ revision: Revision, cells: [(arm: Arm, detail: String?)], arms: [ArmResult]
    ) -> Reason? {
        guard !cells.isEmpty else {
            return nil
        }
        if let reason = Self.reason(revision, arms: arms) {
            return reason
        }
        // One test's reason can't stand for another's.
        let details = Set(cells.map(\.detail))
        return Reason(
            revisions: [revision],
            ran: true,
            detail: details.count == 1
                ? cells.first?.detail : "\(details.count) different reasons, given with the tests"
        )
    }

    /// Of a revision whose own tests, in its own arm, gave nothing.
    private static func reason(_ revision: Revision, arms: [ArmResult]) -> Reason? {
        // A hybrid's own detail only says that it uses its pure arm's workspace.
        let pure = arms.first { $0.arm == Arm(production: revision, tests: revision) }
        guard let pure, pure.status == .infra else {
            return nil
        }
        let ran = pure.tests.contains { $0.cell.map { !isInfra($0.outcome) } ?? false }
        return Reason(revisions: [revision], ran: ran, detail: pure.statusDetail)
    }
}
