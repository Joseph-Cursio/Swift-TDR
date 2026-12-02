import Foundation
import RevidCore

/// NFR-1: replaces the run's scratch directory (`$TMPDIR/revid-arms/<uuid>`, in either of
/// macOS's spellings) with `<run>` in everything the report carries, so two runs of the same
/// commits print the same bytes. E89: a SwiftPM temporary directory's random suffix
/// (`TemporaryDirectory.1dGFzO`) reads `TemporaryDirectory.<tmp>` (``temporaryDirectories(in:)``).
/// E93: the machine's temporary-directory root (`/var/folders/…/T`) reads `<tmp>` (``TemporaryRoot``),
/// after the scratch directory under it. `PackagePaths` applies the same scrub before a log is
/// bounded (NO-2), so a cut never leaves a per-run or per-machine fragment.
struct RunPathScrubber: Sendable {
    static let placeholder = "<run>"
    static let temporaryPlaceholder = "TemporaryDirectory.<tmp>"
    private let spellings: [String]
    /// E93: the temporary-directory root, the process's unless a test supplies its own.
    let temporaryRoot: TemporaryRoot

    init(scratch: String, temporaryRoot: TemporaryRoot = .process) {
        let other = scratch.hasPrefix("/private/") ? String(scratch.dropFirst("/private".count)) : "/private" + scratch
        spellings = [scratch, other].sorted { $0.count > $1.count }
        self.temporaryRoot = temporaryRoot
    }

    func scrub(_ text: String) -> String {
        let scratchFree = spellings.reduce(text) { $0.replacingOccurrences(of: $1, with: Self.placeholder) }
        return Self.machinePaths(in: scratchFree, temporaryRoot: temporaryRoot)
    }

    /// E89, E93: `text` with the temporary-directory root and SwiftPM's temporary directories'
    /// random suffixes scrubbed, the per-machine and per-run parts no scratch scrub reaches.
    static func machinePaths(in text: String, temporaryRoot: TemporaryRoot = .process) -> String {
        temporaryDirectories(in: temporaryRoot.scrub(text))
    }

    /// E89: `text` with each SwiftPM temporary directory's random suffix replaced. SwiftPM's
    /// `createTemporaryDirectory` names the directory `TemporaryDirectory.` plus six letters or
    /// digits, so only a path component of that shape matches: a file `TemporaryDirectory.swift`
    /// (five letters), `TemporaryDirectory.Helper.swift`, an identifier such as
    /// `TemporaryDirectory.create()` or `MyTemporaryDirectory.cleanup` (no `/` before it) keep
    /// their spelling.
    static func temporaryDirectories(in text: String) -> String {
        text.replacing(
            /\/TemporaryDirectory\.[A-Za-z0-9]{6}(?![A-Za-z0-9_]|\.[A-Za-z0-9])/,
            with: "/" + temporaryPlaceholder
        )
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
