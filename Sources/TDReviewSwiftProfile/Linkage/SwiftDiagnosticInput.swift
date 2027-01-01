import TDReviewCore

/// X3's input for one row (E46): which dropped or silenced row and the issues of its R10
/// DNC(unit) cell (`row.cell(.r10)?.issues` when `row.outcome(.r10) == .dncUnit`).
public struct SwiftDiagnosticInput: Hashable, Sendable {
    /// Which row (`MatrixRow.identity`): rows can share a key (E119).
    public var row: RowIdentity
    /// The R10 DNC(unit) cell's issues, whose details are the compiler diagnostics in the test's
    /// body or context (E97).
    public var issues: [IssueEvidence]

    /// An input from its parts.
    public init(row: RowIdentity, issues: [IssueEvidence]) {
        self.row = row
        self.issues = issues
    }
}
