import Foundation
@testable import RevidCore
import Testing

/// Appendix A, M1 variant: the headline, the test-quality block and the table of `ledger-pr42`
/// (FI-10, TQ-1, TQ-4, RP-2, RP-3). The TQ-6 `lead:` line and the WL-4 hunk view are the next
/// increment, so they are not part of this golden.
@Suite("Appendix A ledger-pr42 (M1 variant)")
struct LedgerGoldenTests {
    static func report() throws -> MatrixReport {
        let outcome = try LedgerFixture.outcome()
        let header = ClassificationHeader(
            base: "3f1c2ab", baseSelection: "merge-base", head: "7a44e10", headSelection: "HEAD", packagePath: ".",
            toolVersion: "0.1.0-dev", profile: "swift", profileVersion: "0.1.0-dev"
        )
        var report = MatrixReport(
            header: header, tier: .two,
            headline: MatrixHeadline(
                baseBroken: nil, changed: outcome.report.changed, total: outcome.rows.count, held: 208
            ),
            rows: outcome.rows.sorted { $0.key < $1.key }, arms: [],
            repetition: RepetitionProtocol(runs: 3, repeatedRows: 3),
            controls: [], changedPaths: [], disclosures: [], warnings: []
        )
        report.findings = outcome.report
        report.linkage = LedgerFixture.linkage
        return report
    }

    @Test("The headline and the test-quality block read as A.1's M1 variant")
    func headline() throws {
        let report = try Self.report()
        let lines = try HeadlineRenderer.lines(#require(report.findings), baseBroken: nil)
        #expect(lines == [
            "3 of 215 tests change outcome between old and new code (2 suspicious · 1 expected).",
            "3 suspicious · 1 note · 1 indeterminate · 1 uninformative · 1 expected · held: 208; whether they execute "
                + "the change: unknown",
            "Test quality: new/modified tests: 1 of 4 discriminate (N1) · 2 pass on old code too (N3, M2) · "
                + "1 no before-evidence (N2) · guarantees removed: 1 (X1r)",
            "              mutation: not run (test strength on changed lines unknown)",
        ])
    }

    @Test("The table: A.1's rows, levels, findings and where to look, then the collapse line")
    func table() throws {
        let lines = FindingTableRenderer.lines(try Self.report(), all: false)
        #expect(lines.count == 9)
        #expect(lines.last == "… 208 held rows collapsed (--all)")
        let body = lines.dropFirst().dropLast().map { line in
            line.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        }
        #expect(body.map { $0.prefix { $0 != " " } } == [
            "suspicious", "suspicious", "suspicious", "note", "indeterminate", "uninformative", "expected",
        ])
        #expect(body == [
            "suspicious LedgerTests.LegacyTests/testTruncatesNegative() dropped PASS · FAIL@A · X1r Replaced; confirm "
                + "intent · unconfirmed (parallel) Money.swift:41-58 [static] ↔ roundsNegativeHalfAwayFromZero()",
            "suspicious LedgerTests.FormatterTests/formatsZeroAmount() unchanged PASS · · FAIL@A U2 Regression · "
                + "unconfirmed (parallel) Formatter.swift:88-95 [static]",
            "suspicious LedgerTests.MoneyTests/totalOfEmptyIsZero() modified-assertive PASS PASS PASS PASS M2 Possibly "
                + "weakened (looser) Money.swift:12-19 [static]",
            "note LedgerTests.MoneyTests/parsesCurrencyCode() new · PASS · PASS N3 Does not discriminate no changed "
                + "symbol referenced",
            "indeterminate LedgerTests.ClockTests/expiresAfterTimeout() unchanged PASS · · FLAKY(2/3) R11 FLAKY(2/3)",
            "uninformative LedgerTests.ExchangeTests/convertsWithRate(rate:) new · DNC · PASS N2 New API covered "
                + "Exchange.swift:1-30 [static]",
            "expected LedgerTests.MoneyTests/roundsNegativeHalfAwayFromZero() new · FAIL@A · PASS N1 Demonstrates "
                + "change · unconfirmed (parallel) Money.swift:41-58 [static]",
        ])
    }

    @Test("The X1r finding links its replacement (FI-6)")
    func replacement() throws {
        let row = try #require(try LedgerFixture.outcome().rows.first { $0.key == LedgerFixture.truncates })
        let finding = try #require(row.verdict?.primaryFinding)
        #expect(finding.rule == .x1r)
        #expect(finding.links.replacement == [LedgerFixture.roundsNegative])
    }
}
