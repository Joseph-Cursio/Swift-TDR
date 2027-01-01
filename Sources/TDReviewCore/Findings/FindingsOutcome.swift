/// The findings engine's output: the rows with their verdicts, and the report-level findings.
public struct FindingsOutcome: Sendable {
    public var rows: [MatrixRow]
    public var report: FindingsReport

    public init(rows: [MatrixRow], report: FindingsReport) {
        self.rows = rows
        self.report = report
    }
}
