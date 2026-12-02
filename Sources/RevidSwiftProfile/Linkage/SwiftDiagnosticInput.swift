import RevidCore

/// X3's input for one row (E46): a dropped or silenced row's key and the issues of its R10
/// DNC(unit) cell (`row.cell(.r10)?.issues` when `row.outcome(.r10) == .dncUnit`).
public struct SwiftDiagnosticInput: Hashable, Sendable {
    /// The row's key (`MatrixRow.key`).
    public var key: TestKey
    /// The R10 DNC(unit) cell's issues, whose details are the compiler diagnostics in the test's
    /// body or context (E97).
    public var issues: [IssueEvidence]

    /// An input from its parts.
    public init(key: TestKey, issues: [IssueEvidence]) {
        self.key = key
        self.issues = issues
    }
}
