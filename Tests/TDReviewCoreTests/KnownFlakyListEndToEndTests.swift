import Foundation
import TDReviewCore
import Testing

/// E128 on a real package, through `td-review pr`. Runs only with `TD_REVIEW_E2E=1`.
@Suite(
    "The known-flaky list end to end (TD_REVIEW_E2E=1)",
    .enabled(if: ProcessInfo.processInfo.environment["TD_REVIEW_E2E"] == "1"),
    .serialized
)
struct KnownFlakyListEndToEndTests {
    /// Issue 75: a listed test breaks, and the pull request lists another that passes every time.
    @Test("CF-2, E128: a listed test that breaks is named below the counts, and a test put on the list in a warning")
    func knownFlakyList() throws {
        let fixture = try GitFixture()
        defer { fixture.remove() }
        _ = try PRCommandFindingsEndToEndTests.commitBase(fixture)
        try fixture.write(".td-review.yml", "tier: 0\nknown_flaky: [LedgerTests/formatsZero()]\n")
        let base = try fixture.commit("config")
        try fixture.write("Sources/Ledger/Formatter.swift", PRCommandFindingsEndToEndTests.headFormatter)
        try fixture.write(
            ".td-review.yml", "tier: 0\nknown_flaky: [LedgerTests/formatsZero(), LedgerTests/truncatesHalf()]\n"
        )
        let head = try fixture.commit("head")
        let run = try CLIRun.tdReview([
            "pr", "--provenance", "--package-path", fixture.root.path, "--base", base, "--head", head
        ])
        #expect(run.status == ExitStatus.completed.rawValue)
        #expect(run.stdout.hasPrefix("0 of 3 tests change outcome between old and new code.\n"))
        #expect(run.stdout.contains("\n1 test on the known-flaky list would otherwise be suspicious or above: "
            + "LedgerTests/formatsZero() (U2 Regression) · passing or failing alike in all 3 runs\n"))
        #expect(run.stdout.contains("\nwarning: the PR puts 1 test on the known-flaky list, so once it is merged a "
            + "regression there is only a note (CF-2); here, old code → new code: "
            + "LedgerTests/truncatesHalf() (PASS → PASS)\n"))
    }
}
