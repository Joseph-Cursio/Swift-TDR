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
    /// as the first; any disagreement is FLAKY(red / runs). Repeats without a behavioural
    /// outcome are left out of the comparison.
    public static func combine(_ first: CellResult, repeats: [CellResult]) -> CellResult {
        guard let symbol = first.outcome.ruleSymbol, first.outcome.isBehavioural else {
            return first
        }
        let behavioural = repeats.filter(\.outcome.isBehavioural)
        guard behavioural.contains(where: { $0.outcome.ruleSymbol != symbol }) else {
            return first
        }
        let all = [first] + behavioural
        let red = all.count { $0.outcome.group == .red }
        let issues = all.flatMap(\.issues)
        return CellResult(outcome: .flaky(failures: red, runs: all.count), issues: issues, provenance: first.provenance)
    }
}
