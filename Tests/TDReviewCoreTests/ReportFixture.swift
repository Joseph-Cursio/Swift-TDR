@testable import TDReviewCore

/// Builds a `td-review pr` report from rows and a findings context, for tests that render it.
enum ReportFixture {
    static let header = ClassificationHeader(
        base: "3f1c2ab", baseSelection: "merge-base", head: "7a44e10", headSelection: "HEAD", packagePath: ".",
        toolVersion: "0.1.0-dev", profile: "swift", profileVersion: "0.1.0-dev"
    )

    /// The report of `rows` judged under `context`, with the context's linkage, arms and tier.
    static func report(
        _ rows: [MatrixRow], context: FindingsContext = FindingsFixture.context()
    ) throws -> MatrixReport {
        let outcome = try FindingsFixture.evaluate(rows, context: context)
        var report = MatrixReport(
            header: header, tier: context.tier,
            headline: MatrixHeadline(
                baseBroken: context.baseBroken, changed: outcome.report.changed, total: rows.count,
                held: outcome.report.held, headBroken: context.headBroken
            ),
            rows: outcome.rows.sorted { $0.key < $1.key }, arms: context.arms,
            repetition: RepetitionProtocol(runs: 3, repeatedRows: 1),
            controls: [], changedPaths: context.changedPaths, disclosures: [], warnings: []
        )
        report.findings = outcome.report
        report.linkage = context.linkage
        return report
    }

    /// A context whose changed paths are test files only (E47's test-only PR).
    static func testOnly(_ context: FindingsContext = FindingsFixture.context()) -> FindingsContext {
        var copy = context
        copy.changedPaths = [
            ChangedPath(path: "Tests/LibTests/S.swift", change: .modified, pathClass: .test, module: "LibTests"),
        ]
        return copy
    }
}
