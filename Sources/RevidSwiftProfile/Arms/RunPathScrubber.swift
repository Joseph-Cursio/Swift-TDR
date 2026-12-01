import Foundation
import RevidCore

/// NFR-1: replaces the run's scratch directory (`$TMPDIR/revid-arms/<uuid>`, in either of
/// macOS's spellings) with `<run>` in everything the report carries, so two runs of the same
/// commits print the same bytes.
struct RunPathScrubber {
    static let placeholder = "<run>"
    private let spellings: [String]

    init(scratch: String) {
        let other = scratch.hasPrefix("/private/") ? String(scratch.dropFirst("/private".count)) : "/private" + scratch
        spellings = [scratch, other].sorted { $0.count > $1.count }
    }

    func scrub(_ text: String) -> String {
        spellings.reduce(text) { $0.replacingOccurrences(of: $1, with: Self.placeholder) }
    }

    func scrub(_ arm: ArmResult) -> ArmResult {
        var scrubbed = arm
        scrubbed.statusDetail = arm.statusDetail.map(scrub)
        scrubbed.buildLog = arm.buildLog.map(scrub)
        scrubbed.buildDiagnostics = arm.buildDiagnostics.map(scrub)
        let scrubResult = { (test: TestRunResult) -> TestRunResult in
            var result = test
            result.cell = test.cell.map(scrub)
            return result
        }
        scrubbed.tests = arm.tests.map(scrubResult)
        scrubbed.selectionTests = arm.selectionTests.map(scrubResult)
        scrubbed.warnings = arm.warnings.map(scrub)
        return scrubbed
    }

    func scrub(_ row: MatrixRow) -> MatrixRow {
        var scrubbed = row
        scrubbed.cells = row.cells.map { armCell in
            var cell = armCell
            cell.cell = scrub(armCell.cell)
            cell.fullRunCell = armCell.fullRunCell.map(scrub)
            return cell
        }
        return scrubbed
    }

    func scrub(_ cell: CellResult) -> CellResult {
        var scrubbed = cell
        if case .infra(let raw) = cell.outcome {
            scrubbed.outcome = .infra(raw: raw.map(scrub))
        }
        scrubbed.issues = cell.issues.map(scrub)
        scrubbed.log = cell.log.map(scrub)
        return scrubbed
    }

    func scrub(_ issue: IssueEvidence) -> IssueEvidence {
        var scrubbed = issue
        scrubbed.message = scrub(issue.message)
        scrubbed.details = issue.details.map(scrub)
        return scrubbed
    }
}
