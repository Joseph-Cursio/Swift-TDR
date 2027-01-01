import TDReviewCore

/// EX-4: one test tree's state in a workspace after repair: what was excluded and why.
struct WorkspaceState: Hashable, Sendable {
    /// Package-relative files emptied by repair.
    var excluded: Set<String> = []
    /// E145: the tests left out of a file that is otherwise kept, by file, as their declarations' lines.
    var leftOut: [String: Set<LineSpan>] = [:]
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
    /// E145: ``failure`` is the last build's, of a workspace in which nothing outside the repair scope has an error.
    var failedAfterRepair = false
    /// E145: the files of left-out tests that other code needs, by which this attempt was broken off.
    var neededFiles: Set<String> = []
    /// E145: what earlier attempts found had to be emptied whole.
    var wholeFiles: [WholeFileRepair] = []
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

    /// E145: the line that decided that `file` was excluded whole: the first with a diagnostic outside all of `tests`,
    /// else the first with a diagnostic.
    func decidingLine(in file: String, tests: [RepairTest]) -> Int? {
        let lines = (diagnosticLines[file] ?? []).sorted()
        return lines.first { TestRemoval.holders(of: [$0], in: tests) == nil } ?? lines.first
    }

    var report: RepairReport {
        var repair = RepairReport(
            rounds: rounds,
            failedTargets: failedTargets.map { TargetFailure(target: $0.key, reason: $0.value) }
        )
        repair.wholeFiles = wholeFiles
        return repair
    }
}
