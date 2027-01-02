import Foundation
@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)

/// TQ-1, TQ-4, TQ-5, NZ-2, E47, FI-9: the report-level findings and their text.
@Suite("Findings report")
struct FindingsReportTests {
    @Test("TQ-1: an M4, an M6 and an M8 row each land in their bucket, and the buckets sum to n")
    func buckets() throws {
        let rows = [
            Fixture.row(.modifiedAssertive, [.r00: .pass, .r10: failA, .r01: .pass, .r11: .pass], name: "m4()"),
            Fixture.row(.modifiedAssertive, [.r00: failA, .r10: failA, .r01: .pass, .r11: .pass], name: "m6()"),
            Fixture.row(.modifiedStructural, [.r00: .pass, .r10: .dncUnit, .r01: .pass, .r11: .pass], name: "m8()"),
            Fixture.row(.new, [.r01: .flaky(failures: 1, runs: 3), .r11: .pass], name: "gated()"),
        ]
        let block = try Fixture.evaluate(rows).report.testQuality
        #expect(block.population == 4)
        #expect(block.count(.loosenedToPass) == 1)
        #expect(block.count(.editedWhileRed) == 1)
        #expect(block.count(.indeterminate) == 2)
        #expect(block.buckets.reduce(0) { $0 + $1.count } == block.population)
        let line = TestQualityRenderer.lines(block)[0]
        #expect(line.contains("2 indeterminate (M8, gated)"))
    }

    @Test("TQ-1: a PR with no new or modified tests says so; TQ-4's not-run line follows")
    func noNewTests() throws {
        let block = try Fixture.evaluate([Fixture.row(.unchanged, [.r00: .pass, .r11: .pass])]).report.testQuality
        #expect(TestQualityRenderer.lines(block) == [
            "Test quality: no new or modified tests: any test-first reading rests on unchanged tests only",
            "              mutation: not run (test strength on changed lines unknown)",
        ])
    }

    @Test("TQ-1: a randomised N3 reads no counterexample in its trial budget, shown once")
    func randomised() throws {
        let facts = RowFacts(flags: [.randomisedInputs], trialBudgets: [100, 100])
        let row = Fixture.row(.new, [.r01: .pass, .r11: .pass], facts: facts)
        let block = try Fixture.evaluate([row]).report.testQuality
        let line = TestQualityRenderer.lines(block)[0]
        #expect(line.contains("1 of 1 pass on old code too (N3; 1 randomised: no counterexample in 100 trials)"))
    }

    @Test("TQ-1: guarantees removed names the X-rule, not a U7 primary")
    func removed() throws {
        let block = try Fixture.evaluate([Fixture.row(.dropped, [.r00: .pass, .r10: .xpass])]).report.testQuality
        #expect(block.removed.rules == [.x02])
    }

    @Test("TQ-5: the block holds no fractional figure")
    func noScore() throws {
        let block = try Fixture.evaluate([Fixture.row(.new, [.r01: failA, .r11: .pass])]).report.testQuality
        let encoded = try #require(String(bytes: JSONEncoder().encode(block), encoding: .utf8))
        #expect(!encoded.contains("."))
    }

    @Test("NZ-2: 120 rows show 50 entries, then 70 more (--all)")
    func cap() throws {
        let rows = (0..<120).map { Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "t\($0)()") }
        var report = try LedgerGoldenTests.report()
        let outcome = try Fixture.evaluate(rows)
        report.rows = outcome.rows
        report.findings = outcome.report
        let lines = FindingTableRenderer.lines(report, all: false)
        #expect(lines.contains("… 70 more (--all)"))
        #expect(lines.count == 1 + 50 + 1)
        #expect(FindingTableRenderer.lines(report, all: true).count == 1 + 120)
    }

    @Test("E47: a test-only PR records C3, and C2 when a row's R00 and R11 differ")
    func testOnly() throws {
        var context = Fixture.context()
        context.changedPaths = [
            ChangedPath(path: "Tests/LibTests/S.swift", change: .modified, pathClass: .test, module: "LibTests"),
        ]
        let quiet = try Fixture.evaluate([Fixture.row(.unchanged, [.r00: .pass, .r11: .pass])], context: context).report
        #expect(quiet.runFindings.map(\.rule) == [.c03])
        let moved = Fixture.row(.modifiedAssertive, [.r00: .pass, .r10: .pass, .r01: failA, .r11: failA])
        let outcome = try Fixture.evaluate([moved], context: context)
        let report = outcome.report
        #expect(report.runFindings.map(\.rule) == [.c02, .c03])
        // Run findings stay out of the level counts: only the row's own primary is counted.
        let level = try #require(outcome.rows.first?.verdict?.level)
        #expect(report.levelCounts == [LevelCount(level: level, count: 1)])
    }

    @Test("E47: a PR changing only Package.swift is not test-only: X2 stays note and there is no C3")
    func manifestOnly() throws {
        var context = Fixture.context()
        context.changedPaths = [
            ChangedPath(path: "Package.swift", change: .modified, pathClass: .manifest, module: nil),
        ]
        let outcome = try Fixture.evaluate([Fixture.row(.dropped, [.r00: .pass, .r10: .pass])], context: context)
        let verdict = try #require(outcome.rows.first?.verdict)
        #expect(verdict.primary == .x02)
        #expect(verdict.level == .note)
        #expect(verdict.primaryFinding.escalation == nil)
        #expect(!outcome.report.runFindings.contains { $0.rule == .c03 })
    }

    @Test("RP-1: dropped tests of a deleted test target are counted and the header says X6 judges them")
    func deletedTestTarget() throws {
        let gone = Fixture.row(.dropped, [.r00: .pass, .r10: .harnessIncompatible(reason: "target removed")])
        let report = try Fixture.evaluate([gone], context: Fixture.withoutTestTargets).report
        #expect(report.removedTargetRows == 1)
        let line = "deleted test targets: their 1 test(s) can't be run on the new code (SW-9), so X6 judges them by "
            + "the removal alone"
        #expect(FindingsProvenance.lines(report, linkage: nil).contains(line))
        #expect(DenyList.violations(in: line).isEmpty)
        let ordinary = try Fixture.evaluate([Fixture.row(.dropped, [.r00: .pass, .r10: .pass])]).report
        #expect(ordinary.removedTargetRows == 0)
        #expect(!FindingsProvenance.lines(ordinary, linkage: nil).contains { $0.hasPrefix("deleted test targets") })
    }

    @Test("E47: C4 fires on more than two changed outcomes outside the touched modules")
    func blastRadius() throws {
        var linkage = Fixture.linkage(["t0()": [Fixture.hunk("Sources/Lib/A.swift", 1, 2)]])
        linkage.moduleReach = ModuleReach(reach: ["LibTests": ["Lib"], "OtherTests": ["Other"]])
        let outside = (0..<3).map { index in
            var row = Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "o\(index)()")
            row.key = TestKey(module: "OtherTests", suitePath: ["S"], name: "o\(index)()")
            return row
        }
        let report = try Fixture.evaluate(outside, context: Fixture.context(linkage: linkage)).report
        #expect(report.runFindings.map(\.rule) == [.c04])
    }

    /// CR1's run findings for R11 with `records`.
    private static func crashFindings(_ records: [UnreproducedCrash]) throws -> [RunFinding] {
        var context = Fixture.context()
        context.arms = [
            ArmResult(
                arm: .r11, status: .ran, fingerprint: EnvironmentFingerprint([:]), isolatedReruns: 3,
                unreproducedCrashes: records
            ),
        ]
        let row = Fixture.row(.unchanged, [.r00: .pass, .r11: .pass])
        return try Fixture.evaluate([row], context: context).report.runFindings
    }

    private static let crashKeys = ["a()", "b()", "c()"].map { Fixture.key($0) }
    private static let crashSuspects = crashKeys.map { PlacedTest(key: $0) }

    @Test("E47, E101: CR1 is one finding per arm with an unreproduced crash; its members are the suspects")
    func crash() throws {
        let suspects = Self.crashSuspects
        let record = UnreproducedCrash(processes: 1, suspects: suspects, rerunAlone: suspects)
        let findings = try Self.crashFindings([record])
        #expect(findings.map(\.line) == [
            "CR1 Unreproduced crash (note): R11: a test process crashed; 3 tests running in it were rerun alone, "
                + "none crashed",
        ])
        #expect(findings.first?.members == Self.crashKeys)
    }

    @Test("E101: CR1's phrase with no test running, in smaller groups, and for several processes")
    func crashShapes() throws {
        let keys = Self.crashSuspects
        let shapes: [(UnreproducedCrash, String)] = [
            (
                UnreproducedCrash(processes: 1, suspects: [], rerunAlone: []),
                "R11: a test process crashed with no test running"
            ),
            (
                UnreproducedCrash(processes: 1, suspects: keys, rerunAlone: [keys[0]]),
                "R11: a test process crashed; 3 tests running in it were rerun alone or in smaller groups (1 alone), "
                    + "none crashed alone"
            ),
            (
                UnreproducedCrash(processes: 2, suspects: keys, rerunAlone: keys),
                "R11: 2 test processes crashed; 3 tests running in them were rerun alone, none crashed"
            ),
            (
                UnreproducedCrash(processes: 3, suspects: keys, rerunAlone: []),
                "R11: 3 test processes crashed; 3 tests running in them were rerun alone or in smaller groups "
                    + "(0 alone), none crashed alone"
            ),
        ]
        for (record, evidence) in shapes {
            let findings = try Self.crashFindings([record])
            #expect(findings.map(\.evidence) == [evidence])
            #expect(DenyList.violations(in: evidence).isEmpty)
        }
    }

    @Test("E101: a selection run's record names the hybrid; two records join on one line, members unioned")
    func crashSelection() throws {
        let keys = Self.crashSuspects
        let selection = UnreproducedCrash(processes: 1, suspects: [keys[2]], rerunAlone: [keys[2]], rerunFor: .r01)
        let only = try Self.crashFindings([selection])
        #expect(only.map(\.evidence) == [
            "R11 (rerunning R01's selection): a test process crashed; 1 tests running in it were rerun alone, "
                + "none crashed",
        ])
        let own = UnreproducedCrash(processes: 1, suspects: [keys[0], keys[1]], rerunAlone: [keys[0], keys[1]])
        let both = try Self.crashFindings([selection, own])
        #expect(both.count == 1)
        #expect(both.first?.evidence == "R11: a test process crashed; 2 tests running in it were rerun alone, none "
            + "crashed; R11 (rerunning R01's selection): a test process crashed; 1 tests running in it were rerun "
            + "alone, none crashed")
        #expect(both.first?.members == Self.crashKeys)
        let line = both.first?.line ?? ""
        #expect(DenyList.violations(in: line).isEmpty)
    }

    @Test("CR1: suspects that share a key are counted and listed apart, by their rows' keys (ID-3, E119)")
    func crashSharedKey() throws {
        let (file, other) = ("Tests/LibTests/S.swift", "Tests/LibTests/T.swift")
        let rows = [(file, 3), (file, 7), (other, 3)].map { path, line in
            var row = Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "o(_:)")
            row.key.tieBreakerFile = path
            let span = LineSpan(start: line, end: line + 1)
            row.headTest = TestDeclaration(key: row.key, span: span, namesakes: 3, twins: path == file ? 2 : 1)
            return row
        }
        let suspects = [(file, 4), (file, 8), (other, 4)].map { path, line in
            PlacedTest(key: Fixture.key("o(_:)"), file: path, line: line)
        }
        var context = Fixture.context()
        let record = UnreproducedCrash(processes: 1, suspects: suspects, rerunAlone: suspects)
        context.arms = [ArmResult(arm: .r11, status: .ran, unreproducedCrashes: [record, record.rerun(for: .r01)])]
        let finding = try #require(try Fixture.evaluate(rows, context: context).report.runFindings.first)
        #expect(finding.evidence?.hasPrefix("R11: a test process crashed; 3 tests running in it were rerun") == true)
        #expect(finding.members == rows.map(\.key))

        // The selection run places the same tests a line up, as the inventory does: still one member per row.
        let moved = suspects.map { PlacedTest(key: $0.key, file: $0.file, line: ($0.line ?? 0) - 1) }
        let selection = UnreproducedCrash(processes: 1, suspects: moved, rerunAlone: moved, rerunFor: .r01)
        context.arms = [ArmResult(arm: .r11, status: .ran, unreproducedCrashes: [record, selection])]
        let both = try #require(try Fixture.evaluate(rows, context: context).report.runFindings.first)
        #expect(both.members == rows.map(\.key))
    }

    @Test("FI-9: the report's templates and the Appendix A golden pass the deny list")
    func denyList() throws {
        let report = try LedgerGoldenTests.report()
        let text = MatrixRenderer.text(report, all: true)
        #expect(DenyList.violations(in: text).isEmpty)
        let gates = [
            GateReason.absent, .notInTier(.zero), .armNotRun("x"), .outcome("FLAKY(1/3)"),
            .selectionDependent(selection: "PASS", full: "FAIL@A"),
        ].map { $0.text(.r01) }
        for template in gates + [TestQualityBlock.mutationNotRun, RowJudge.s4Excluded] {
            #expect(DenyList.violations(in: template).isEmpty, "\(template)")
        }
    }
}
