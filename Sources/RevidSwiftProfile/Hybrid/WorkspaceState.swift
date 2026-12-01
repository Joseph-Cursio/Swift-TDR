import RevidCore

/// EX-4: one test tree's state in a workspace after repair: what was excluded and why.
struct WorkspaceState: Hashable, Sendable {
    /// Package-relative files emptied by repair.
    var excluded: Set<String> = []
    /// Diagnostic lines per excluded file, over every round.
    var diagnosticLines: [String: Set<Int>] = [:]
    /// Test targets given up, by name, with the reason.
    var failedTargets: [String: String] = [:]
    /// Roots of the failed targets, emptied.
    var emptiedRoots: [String] = []
    var rounds: [RepairRound] = []
    /// The workspace's production code (or something outside the repair scope) did not build.
    var failure: String?
    /// The failed build's evidence when ``failure`` is set.
    var failureDiagnostics: [IssueEvidence] = []
    var failureLog: String?

    var report: RepairReport {
        RepairReport(
            rounds: rounds,
            failedTargets: failedTargets.map { TargetFailure(target: $0.key, reason: $0.value) }
        )
    }
}
