import RevidCore

/// EX-4: one test tree's state in a workspace after repair: what was excluded and why.
struct WorkspaceState: Hashable, Sendable {
    /// Package-relative files emptied by repair.
    var excluded: Set<String> = []
    /// Diagnostic lines per excluded file, over every round.
    var diagnosticLines: [String: Set<Int>] = [:]
    /// E97: the compiler's messages per excluded file and line, over every round, so a DNC
    /// cell can carry the diagnostics X3 reads (E46).
    var diagnosticMessages: [String: [Int: Set<String>]] = [:]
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

    /// EX-4: records one diagnostic of a file repair excludes.
    mutating func record(_ error: BuildError) {
        diagnosticLines[error.path, default: []].insert(error.line)
        diagnosticMessages[error.path, default: [:]][error.line, default: []].insert(error.message)
    }

    /// E97: the diagnostics of `file` on a line in `spans`, by line then message, each written
    /// `path:line: message`.
    func diagnostics(in file: String, spans: [LineSpan]) -> [String] {
        (diagnosticMessages[file] ?? [:])
            .filter { line, _ in spans.contains { $0.start <= line && line <= $0.end } }
            .sorted { $0.key < $1.key }
            .flatMap { line, messages in messages.sorted().map { "\(file):\(line): \($0)" } }
    }

    var report: RepairReport {
        RepairReport(
            rounds: rounds,
            failedTargets: failedTargets.map { TargetFailure(target: $0.key, reason: $0.value) }
        )
    }
}
