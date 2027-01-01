import Foundation
import TDReviewCore

/// NFR-1: replaces the run's scratch directory (`$TMPDIR/td-review-arms/<uuid>`, in either of
/// macOS's spellings) with `<run>` in everything the report carries, so two runs of the same
/// commits print the same bytes. E89: a SwiftPM temporary directory's random suffix
/// (`TemporaryDirectory.1dGFzO`) reads `TemporaryDirectory.<tmp>` (``temporaryDirectories(in:)``).
/// E93, E114: the machine's temporary-directory root (`/var/folders/…/T`) reads `<tmp>` and the home
/// directory `<home>` (``MachineRoots``), after the scratch directory. `PackagePaths` applies the same
/// scrub before a log is bounded (NO-2), so a cut never leaves a per-run or per-machine fragment.
/// E116: the value of a variable `--pass-env` names reads `<NAME>`.
struct RunPathScrubber: Sendable {
    static let placeholder = "<run>"
    static let temporaryPlaceholder = "TemporaryDirectory.<tmp>"
    private let spellings: [String]
    /// E93, E114: the machine's roots, the process's unless a test supplies its own.
    let machineRoots: MachineRoots
    /// NFR-13: blanked after the scratch directory, which holds a random name and which a value may be
    /// a parent of (NFR-1), and before the roots, which would change a value that is a path.
    let redactor: Redactor

    init(scratch: String, machineRoots: MachineRoots = .process, redactions: [Redaction] = []) {
        let other = scratch.hasPrefix("/private/") ? String(scratch.dropFirst("/private".count)) : "/private" + scratch
        spellings = [scratch, other].sorted { $0.count > $1.count }
        self.machineRoots = machineRoots
        redactor = Redactor(redactions)
    }

    func scrub(_ text: String) -> String {
        let scratchFree = spellings.reduce(text) { $0.replacingOccurrences(of: $1, with: Self.placeholder) }
        return Self.machinePaths(in: redact(scratchFree), machineRoots: machineRoots)
    }

    /// E116: `text` without the values `--pass-env` passed.
    func redact(_ text: String) -> String {
        redactor.redact(text)
    }

    /// E116: `issue` with the passed values back, for a reader that compares names and prints none of
    /// this: a value may be the name of the very symbol a diagnostic misses (X3).
    func restored(_ issue: IssueEvidence) -> IssueEvidence {
        var restored = issue
        restored.message = redactor.restore(issue.message)
        restored.details = issue.details.map(redactor.restore)
        return restored
    }

    /// E89, E93, E114: `text` with the machine's roots and SwiftPM's temporary directories' random
    /// suffixes scrubbed, the per-machine and per-run parts no scratch scrub reaches.
    static func machinePaths(in text: String, machineRoots: MachineRoots = .process) -> String {
        temporaryDirectories(in: machineRoots.scrub(text))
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

    /// The issues are sorted again: a scrubbed location sorts elsewhere than its path did, and EX-5 joins
    /// the first run's scrubbed issues with the repeats' own (NFR-1, E114).
    func scrub(_ cell: CellResult) -> CellResult {
        var scrubbed = cell
        if case .infra(let raw) = cell.outcome {
            scrubbed.outcome = .infra(raw: raw.map(scrub))
        }
        scrubbed.issues = cell.issues.map(scrub).sorted(by: IssueEvidence.precedes)
        scrubbed.log = cell.log.map(scrub)
        return scrubbed
    }

    /// E114: the location too, since an issue outside the package (an interface file of the toolchain)
    /// keeps its absolute path. A package-relative path holds no root.
    func scrub(_ issue: IssueEvidence) -> IssueEvidence {
        var scrubbed = issue
        if var location = issue.location, location.path.hasPrefix("/") {
            location.path = scrub(location.path)
            scrubbed.location = location
        }
        scrubbed.message = scrub(issue.message)
        scrubbed.details = issue.details.map(scrub)
        scrubbed.stackFrames = issue.stackFrames?.map(scrub)
        return scrubbed
    }
}
