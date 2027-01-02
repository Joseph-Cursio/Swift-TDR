import Foundation
@testable import TDReviewCore

/// Reports that reach every optional part of RP-5's document (E53): arms with fingerprints,
/// overlays, repair rounds, selections and build diagnostics; cells with issues, stack frames,
/// logs and full-run cells; row facts, a match and a case delta; changed paths; module reach;
/// and the report variants of the FI-9 test.
enum DocumentFixture {
    private typealias Fixture = FindingsFixture

    static let failA = Outcome.fail(site: .assertion)

    /// An arm with every optional field set.
    static func arm(_ arm: Arm) -> ArmResult {
        let key = Fixture.key("t()")
        let suspects = [PlacedTest(key: key)]
        let issue = IssueEvidence(
            location: IssueLocation(path: "Tests/LibTests/S.swift", line: 4, column: 9),
            message: "cannot find 'f' in scope", details: ["note: did you mean 'g'?"]
        )
        let fingerprint = EnvironmentFingerprint(["os": "macOS 27.3", "toolchain": "Swift 6.4", "channels": "stream"])
        return ArmResult(
            arm: arm, status: arm == .r10 ? .buildFailed : .ran,
            statusDetail: arm == .r10 ? "repair exhausted" : nil,
            tests: [TestRunResult(key: key, runnerID: "LibTests.S/t()", file: nil, cell: CellResult(outcome: .pass))],
            channels: ["swift-testing-stream", "xunit"],
            fingerprint: fingerprint,
            buildLog: arm == .r10 ? "Package.swift:5:8: error: 'f' is unavailable" : nil,
            buildDiagnostics: [issue], isolatedReruns: 1,
            unreproducedCrashes: arm == .r11
                ? [UnreproducedCrash(processes: 1, suspects: suspects, rerunAlone: suspects)] : [],
            warnings: ["a warning"],
            selection: arm.isHybrid ? nil : SelectionSummary(hybrid: .r01, keys: [key], isFull: false),
            repair: RepairReport(
                rounds: [
                    RepairRound(number: 1, target: "LibTests", excluded: ["Tests/LibTests/S.swift"], diagnostics: 2),
                ],
                failedTargets: [TargetFailure(target: "OtherTests", reason: "no unit left to exclude")]
            ),
            overlay: arm.isHybrid
                ? OverlaySummary(
                    swapped: ["Tests/LibTests"], loosePaths: 1, emptied: ["Tests/LibTests/T.swift"],
                    gated: [GatedTarget(name: "GoneTests", reason: "declaration differs")]
                )
                : nil,
            key: ArmKeyFixture.key(arm, fingerprint: fingerprint),
            resolutionCutoff: arm.production == .base ? "2025-03-14" : nil
        )
    }

    /// Rows with issues, stack frames, logs, a full-run cell and every row fact.
    static var rows: [MatrixRow] {
        var crashed = Fixture.row(.unchanged, [.r00: .pass, .r11: .crash], name: "crash()")
        let frames = IssueEvidence(
            location: nil, message: "Fatal error", site: .outside, stackFrames: ["Lib.f()", "Lib.g()"],
            provenance: .toolGenerated
        )
        crashed.cells[3].cell = CellResult(outcome: .crash, issues: [frames], log: "signal 5")
        var selected = Fixture.row(.new, [.r01: failA, .r11: .pass], name: "selected()")
        selected.cells[1].run = .selection
        selected.cells[3].fullRunCell = CellResult(outcome: .flaky(failures: 1, runs: 3), log: "flaky")
        let facts = RowFacts(
            direction: .looser, flags: [.randomisedInputs, .configDependent],
            links: [RowLink(kind: .possibleSplit, target: Fixture.key("other()"))],
            supportCauses: [SupportCause(kind: .helper, path: "Tests/LibTests/Helpers.swift")],
            trialBudgets: [100, nil], silenceMarkers: ["@Test(.disabled)"]
        )
        // ID-3: a collision broken by file; a case key (ID-4's form); a location-dependent row.
        var tieBroken = Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "overload()")
        tieBroken.key.tieBreakerFile = "Tests/LibTests/S.swift"
        // E106: a test that folds an unchanged assertion helper carries the flag on an unchanged row.
        tieBroken.facts = tieBroken.facts.adding(.locationDependent).adding(.foldedHelper)
        var withCase = Fixture.row(.new, [.r01: .pass, .r11: .pass], name: "cases(x:)")
        withCase.key.caseKey = "x: 1"
        // ID-6, ID-4: a matched row's match and a parameterised row's static case delta.
        var supportAffected = Fixture.row(
            .supportAffected, [.r00: .pass, .r10: .pass, .r01: .pass, .r11: failA], name: "s()", facts: facts
        )
        supportAffected.match = TestMatch(method: .identicalBody, score: 1, threshold: 1)
        supportAffected.caseDelta = .counted(added: 2, removed: 1)
        return [
            crashed,
            selected,
            tieBroken,
            withCase,
            supportAffected,
            Fixture.row(.unchanged, [.r00: .pass, .r11: .infra(raw: "weird")], name: "infra()"),
            Fixture.row(.dropped, [.r00: .pass, .r10: .harnessIncompatible(reason: "target gone")], name: "gone()"),
        ]
    }

    /// The kitchen-sink report: every arm, rows from ``rows`` linked to a hunk, changed paths.
    static func report() throws -> MatrixReport {
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 3, 9)
        var context = Fixture.context(linkage: Fixture.linkage(["crash()": [hunk], "s()": [hunk]]))
        context.arms = Arm.allCases.map(arm)
        context.changedPaths = [
            ChangedPath(
                path: "Sources/Lib/A.swift", change: .modified, pathClass: .production, module: "Lib",
                dependentTestModules: ["LibTests"]
            ),
            ChangedPath(path: "Tests/LibTests/data.json", change: .added, pathClass: .resourceOrSnapshot, module: nil),
        ]
        var report = try ReportFixture.report(rows, context: context)
        report.controls = [
            DeterminismControl(
                name: "hashing", setting: "SWIFT_DETERMINISTIC_HASHING=1", mayMask: "Set/Dictionary order bugs"
            ),
        ]
        report.disclosures = ["a disclosure"]
        report.warnings = ["a warning"]
        return report
    }

    /// Every report the document tests validate: the golden, the kitchen sink, a report without
    /// findings, two timed reports (E94) and each FI-9 variant.
    static func all() throws -> [(name: String, report: MatrixReport)] {
        var plain = try report()
        plain.findings = nil
        plain.linkage = nil
        var reports: [(name: String, report: MatrixReport)] = [
            ("ledger-pr42", try LedgerGoldenTests.report()), ("kitchen sink", try report()), ("no findings", plain),
            // E94: the timing block, with and without a head build+test.
            ("timed", TimingFixture.timed(try report())),
            // E95: the second slept.
            ("timed, head not built", TimingFixture.timed(plain, RunTiming(
                totalSeconds: 9, classificationSeconds: 1, findingsSeconds: 0, arms: [ArmTiming(arm: .r00)],
                headBuildTestSeconds: nil, suspendedSeconds: 4
            ))),
            ("nothing compared", try NothingComparedTests.report()),
        ]
        for variant in FindingsDenyListTests.variants {
            reports.append((variant.name, try ReportFixture.report(variant.rows, context: variant.context)))
        }
        return reports
    }
}
