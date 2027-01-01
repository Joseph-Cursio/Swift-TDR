import Foundation

/// EX-5: how cells are repeated, and the detection power the header states.
public struct RepetitionProtocol: Hashable, Sendable, Codable {
    /// Runs per repeated cell, the first included (default 3).
    public var runs: Int
    /// Rows whose cells were repeated.
    public var repeatedRows: Int
    /// Runs per repeated hybrid cell (`--repeat-hybrid`).
    public var hybridRuns: Int

    public init(runs: Int, repeatedRows: Int, hybridRuns: Int? = nil) {
        self.runs = runs
        self.repeatedRows = repeatedRows
        self.hybridRuns = hybridRuns ?? runs
    }

    /// EX-5's header line: "a test failing 10% of runs passes 3/3 about 73% of the time".
    public var detectionPower: String {
        let passing = Int((pow(0.9, Double(runs)) * 100).rounded())
        return "a test failing 10% of runs passes \(runs)/\(runs) about \(passing)% of the time"
    }

    /// EX-5: a cell and its repeats. They agree when each reads the same rule symbol (P or R)
    /// as the first; any disagreement is FLAKY(red / runs). A known issue that happened reads as P, since the
    /// test passed; beside such a run, one where the issue didn't happen (XPASS) failed (E127). Repeats that say
    /// neither are left out of the comparison.
    public static func combine(_ first: CellResult, repeats: [CellResult]) -> CellResult {
        guard comparable(first) else {
            return first
        }
        let all = [first] + repeats.filter(comparable)
        let knownIssueHappened = all.contains { $0.outcome == .xfail }
        let failures = all.count { cell in
            cell.outcome.group == .red || (knownIssueHappened && cell.outcome == .xpass)
        }
        guard failures > 0, failures < all.count else {
            return first
        }
        return CellResult(
            outcome: .flaky(failures: failures, runs: all.count), issues: all.flatMap(\.issues),
            provenance: first.provenance
        )
    }

    /// Whether every run says that the test passed, or every run that it failed, in whatever way.
    static func agree(_ first: CellResult, repeats: [CellResult]) -> Bool {
        ([first] + repeats).allSatisfy(comparable) && combine(first, repeats: repeats) == first
    }

    /// Whether a run says that the test passed or that it failed.
    private static func comparable(_ cell: CellResult) -> Bool {
        cell.outcome.isBehavioural || cell.outcome == .xfail
    }
}
