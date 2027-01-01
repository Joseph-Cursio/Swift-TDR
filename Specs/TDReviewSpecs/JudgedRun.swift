import TDReviewCore

/// A run that was judged, whichever way the scenario gave it, for the steps that say what was found.
protocol JudgedRun {
    /// What production code the run's tests are linked to, if the scenario has any code (WL-1).
    var linkage: LinkageReport? { get }

    /// The findings about the run, and what the headline counts.
    func requireReport() throws -> FindingsReport

    /// Every test with its verdict.
    func requireVerdicts() throws -> [(test: TestKey, verdict: RowVerdict)]

    /// The lines the report opens with (RP-2).
    func requireHeadline() throws -> [String]
}
