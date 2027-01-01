import Foundation
import TDReviewCore
import Testing

/// E129 on a real package, through `td-review pr`. Runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "Silenced tests end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct RemovedTestsEndToEndTests {
    private static let testFile = "Tests/LedgerTests/LegacyTests.swift"
    private static let source = "Sources/Ledger/Formatter.swift"

    /// Issue 86: a pull request silences a test that passes, and changes one comment, or the code, in the sources.
    @Test("X2, E129, E141: suspicious beside a changed comment and beside changed code, and named in both", arguments: [
        true, false,
    ])
    func silenced(onlyComment: Bool) throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        let base = try PRCommandFindingsEndToEndTests.commitBase(fixture)
        let test = try String(contentsOf: fixture.root.appendingPathComponent(Self.testFile), encoding: .utf8)
        try fixture.write(Self.testFile, test.replacingOccurrences(of: "@Test func", with: "@Test(.disabled()) func"))
        let code = try String(contentsOf: fixture.root.appendingPathComponent(Self.source), encoding: .utf8)
        try fixture.write(Self.source, code + "\n" + (onlyComment ? "// The end.\n" : "func unused() {}\n"))
        let head = try fixture.commit("head")
        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(run.stdout.contains(
            "\n1 test deleted or silenced: LedgerTests/truncatesHalf() (silenced, X2 Redundant removal)\n"
        ))
        #expect(run.stdout.contains("\n1 suspicious · held: "))
        let reason = "X2 Redundant removal (switched off, though it passes on the new code)"
        #expect(run.stdout.contains(reason) != onlyComment)
        #expect(run.stdout.contains(
            "\nRun: C3 Test-only PR (neutral): only comments or spacing change in 1 production file\n"
        ) == onlyComment)
    }
}
