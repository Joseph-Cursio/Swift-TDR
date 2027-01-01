import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// CF-2 (E60): the known-flaky list is an input; a listed test that flips gives a note and no
/// U2/U3, and a prior never creates a verdict.
@Suite("CF-2: the known-flaky list")
struct KnownFlakyTests {
    static func report(_ rows: [MatrixRow], listed: [String]) throws -> MatrixReport {
        var context = Fixture.context()
        context.knownFlaky = listed
        return try ReportFixture.report(rows, context: context)
    }

    static func verdict(_ report: MatrixReport, _ name: String) throws -> RowVerdict {
        try #require(report.rows.first { $0.key.name == name }?.verdict)
    }

    @Test("A listed test that flips gives a note and no U2: out of k, the U2 kept as a recorded finding")
    func listedFlip() throws {
        let rows = [
            Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "flaky()"),
            Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "real()"),
        ]
        let report = try Self.report(rows, listed: ["LibTests.S/flaky()"])
        let listed = try Self.verdict(report, "flaky()")
        #expect(listed.primary == .knownFlaky)
        #expect(listed.level == .note)
        #expect(!listed.countsInK)
        #expect(listed.has(.u02))
        #expect(listed.annotations.contains("known-flaky (CF-2)"))
        #expect(listed.primaryFinding.label == "Known flaky (CF-2): U2 Regression demoted")
        #expect(listed.primaryFinding.evidence == listed.findings.first { $0.rule == .u02 }?.evidence)
        let unlisted = try Self.verdict(report, "real()")
        #expect(unlisted.primary == .u02)
        #expect(unlisted.countsInK)
        #expect(report.findings?.changed == 1)
        let outcome = try #require(report.findings?.knownFlaky)
        #expect(outcome.listed == 1 && outcome.demoted == 1 && outcome.unmatched.isEmpty)
        #expect(outcome.quieted.map(\.finding) == ["U2 Regression"])
    }

    @Test("U3 is demoted the same way")
    func listedU3() throws {
        let row = Fixture.row(.unchanged, [.r00: failA, .r11: .pass], name: "f()")
        let plain = try Self.verdict(try Self.report([row], listed: []), "f()")
        #expect(plain.primary == .u03)
        let listed = try Self.verdict(try Self.report([row], listed: ["LibTests.S/f()"]), "f()")
        #expect(listed.primary == .knownFlaky)
        #expect(!listed.countsInK)
    }

    @Test("A prior never creates a verdict: a listed row that did not flip keeps its finding, and held stays held")
    func noNewVerdict() throws {
        let rows = [
            Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "held()"),
            Fixture.row(.unchanged, [.r00: .pass, .r11: .flaky(failures: 1, runs: 3)], name: "gated()"),
        ]
        let listed = ["LibTests.S/held()", "LibTests.S/gated()"]
        let plain = try Self.report(rows, listed: [])
        let report = try Self.report(rows, listed: listed)
        let held = try Self.verdict(report, "held()")
        #expect(held == (try Self.verdict(plain, "held()")))
        #expect(held.annotations.isEmpty)
        let gated = try Self.verdict(report, "gated()")
        #expect(gated.primary == (try Self.verdict(plain, "gated()")).primary)
        #expect(gated.annotations.contains("known-flaky (CF-2)"))
        #expect(report.findings?.knownFlaky.demoted == 0)
    }

    @Test("Every listed change of outcome is a note: an N1 too, and it no longer counts as discriminating")
    func belowNote() throws {
        let row = Fixture.row(.new, [.r01: failA, .r11: .pass], name: "n()")
        let report = try Self.report([row], listed: ["LibTests.S/n()"])
        let verdict = try Self.verdict(report, "n()")
        #expect(verdict.primary == .knownFlaky)
        #expect(verdict.has(.n01))
        #expect(!verdict.countsInK)
        #expect(report.findings?.discriminating == 0)
        #expect(report.findings?.lead.view == .hunks)
    }

    @Test("A demoted M3 is not discriminating evidence: TQ-1, the headline and TQ-6's lead leave it out")
    func demotedM3() throws {
        let row = Fixture.row(.modifiedAssertive, [.r00: .pass, .r10: failA, .r01: failA, .r11: .pass], name: "m()")
        let plain = try Self.report([row], listed: [])
        #expect(try Self.verdict(plain, "m()").primary == .m03)
        #expect(plain.findings?.discriminating == 1)
        let report = try Self.report([row], listed: ["LibTests.S/m()"])
        #expect(try Self.verdict(report, "m()").primary == .knownFlaky)
        #expect(report.findings?.discriminating == 0)
        #expect(report.findings?.lead.line == "lead: no discriminating or flipped tests: hunk view first")
        let quality = try #require(report.findings?.testQuality)
        #expect(quality.buckets.allSatisfy { $0.bucket == .indeterminate || $0.isEmpty }, "\(quality.buckets)")
    }

    @Test("A test the PR renamed or moved is listed by its base name, the name the base commit's file uses")
    func renamed() throws {
        var row = Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "moved()")
        row.baseKey = Fixture.key("original()")
        let report = try Self.report([row], listed: ["LibTests.S/original()"])
        #expect(try Self.verdict(report, "moved()").primary == .knownFlaky)
        #expect(report.findings?.knownFlaky.demoted == 1)
        #expect(report.findings?.knownFlaky.unmatched.isEmpty == true)
    }

    @Test("A listed flip never fires a run-level rule: C2 leaves it out of a test-only PR")
    func runLevel() throws {
        let rows = [Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "f()")]
        var context = ReportFixture.testOnly()
        let plain = try ReportFixture.report(rows, context: context)
        #expect(plain.findings?.runFindings.contains { $0.rule == .c02 } == true)
        context.knownFlaky = ["LibTests.S/f()"]
        let listed = try ReportFixture.report(rows, context: context)
        #expect(listed.findings?.runFindings.contains { $0.rule == .c02 } == false)
        #expect(listed.findings?.runFindings.contains { $0.rule == .c03 } == true)
    }

    @Test("The provenance says what the list did, names keys no row has, and none when nothing is listed")
    func provenance() throws {
        let rows = [Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "flaky()")]
        let report = try Self.report(rows, listed: ["LibTests.S/flaky()", "Typo.S/gone()"])
        let text = MatrixRenderer.text(report, all: false)
        #expect(text.contains("· known-flaky list (CF-2): 2 test(s) listed; 1 change(s) of outcome read as notes "
            + "and are not counted in k\n"))
        #expect(text.contains("· known-flaky list (CF-2): no row has Typo.S/gone()\n"))
        #expect(text.contains("Known flaky (CF-2): U2 Regression demoted · known-flaky (CF-2)"))
        let none = MatrixRenderer.text(try Self.report(rows, listed: []), all: false, fullProvenance: true)
        #expect(none.contains("· known-flaky list (CF-2): none configured; no transition is demoted\n"))
        for output in [text, MarkdownComment.render(report)] {
            #expect(DenyList.violations(in: output).isEmpty, "\(DenyList.violations(in: output))")
        }
    }

    @Test("The known-flaky note is not a §7.7 rule: the table, its fingerprint and the rule document leave it out")
    func notATableRule() throws {
        #expect(!RuleID.tableRules.contains(.knownFlaky))
        #expect(try RuleTable.standard().specs.allSatisfy { $0.id != .knownFlaky })
        #expect(RuleID.u02 < .knownFlaky)
        #expect(RuleID.gate < .knownFlaky)
    }
}
