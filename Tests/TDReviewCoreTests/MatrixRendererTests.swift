import Foundation
import TDReviewCore
import Testing

/// RP-1–RP-3, FI-9: the `td-review pr` report.
@Suite("td-review pr report: headline first, matrix, evidence, provenance")
struct MatrixRendererTests {
    private static let header = ClassificationHeader(
        base: String(repeating: "a", count: 40), baseSelection: "given: v1",
        head: String(repeating: "b", count: 40), headSelection: "HEAD",
        packagePath: ".", toolVersion: "0.1.0-dev", profile: "swift", profileVersion: "0.1.0-dev"
    )

    private static func row(_ name: String, _ changeClass: ChangeClass, r00: Outcome, r11: Outcome) -> MatrixRow {
        let key = TestKey(module: "M", suitePath: ["S"], name: name)
        var cells = Arm.allCases.map { ArmCell(arm: $0, cell: CellResult(outcome: .notMeaningful)) }
        cells[0] = ArmCell(arm: .r00, cell: CellResult(outcome: r00))
        let location = IssueLocation(path: "Tests/M/S.swift", line: 4, column: 9)
        let issue = IssueEvidence(location: location, message: "boom")
        cells[3] = ArmCell(arm: .r11, cell: CellResult(outcome: r11, issues: r11.group == .red ? [issue] : []))
        var row = MatrixRow(
            key: key, baseKey: key, headKey: key, changeClass: changeClass, framework: "swift-testing",
            file: "Tests/M/S.swift", cells: cells
        )
        row.changesOutcome = MatrixBuilder.changesOutcome(row, tier: .zero)
        return row
    }

    private static let diagnostic = IssueEvidence(location: IssueLocation(path: "x.swift", line: 1), message: "bad")

    private static func report(
        _ rows: [MatrixRow], broken: String? = nil, heldLossy: Int = 0, runs: Int = 3
    ) -> MatrixReport {
        let headline = MatrixHeadline(
            baseBroken: broken, changed: broken == nil ? 1 : nil, total: rows.count, held: 1,
            heldPassedOrSkipped: heldLossy
        )
        let fingerprint = { (channels: String) in
            EnvironmentFingerprint(["toolchain": "Swift 6.4", "channels": channels, "pinned": "TZ=UTC"])
        }
        return MatrixReport(
            header: header,
            tier: .zero,
            headline: headline,
            rows: rows,
            arms: [
                ArmResult(
                    arm: .r00, status: .ran, fingerprint: fingerprint("stream 6.4"),
                    key: ArmKeyFixture.key(.r00, fingerprint: fingerprint("stream 6.4"))
                ),
                ArmResult(
                    arm: .r11, status: .buildFailed, fingerprint: fingerprint("stream 6.4; xctest-xunit"),
                    buildLog: "a\nx.swift:1: error: bad", buildDiagnostics: [diagnostic],
                    key: ArmKeyFixture.key(.r11, fingerprint: fingerprint("stream 6.4; xctest-xunit"))
                ),
            ],
            repetition: RepetitionProtocol(runs: runs, repeatedRows: runs > 1 ? 1 : 0),
            controls: [DeterminismControl(name: "hashing", setting: "SWIFT_DETERMINISTIC_HASHING=1", mayMask: "order")],
            changedPaths: [],
            disclosures: ["tier 0: R01 and R10 not run"],
            warnings: ["w"]
        )
    }

    @Test("Headline, then rows that change outcome first, held rows collapsed, evidence and provenance")
    func layout() {
        let text = MatrixRenderer.text(Self.report([
            Self.row("held()", .unchanged, r00: .pass, r11: .pass),
            Self.row("flips()", .unchanged, r00: .pass, r11: .fail(site: .assertion)),
        ]), all: false)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        // RP-2: the headline comes first; versions and commits are in the provenance block.
        #expect(lines[0] == "1 of 2 tests change outcome between old and new code")
        #expect(lines[1] == "held: 1; whether they execute the change: unknown")
        let base = String(repeating: "a", count: 40)
        #expect(text.contains("Provenance:\n  td-review 0.1.0-dev · profile swift 0.1.0-dev\n  base: \(base)"))
        // RP-3: test, then class.
        #expect(text.contains("  test         class      R00   R01  R10  R11\n"))
        #expect(text.contains("  M.S/flips()  unchanged  PASS  ·    ·    FAIL@A\n"))
        #expect(!text.contains("held()  PASS"))
        #expect(text.contains("1 held rows collapsed (--all lists them)"))
        #expect(text.contains("  M.S/flips() R11 FAIL@A: boom (Tests/M/S.swift:4:9)"))
        #expect(text.contains("  R11: build-failed\n    x.swift:1: bad"))
        #expect(text.contains(
            "  toolchain: Swift 6.4\n  R00 channels: stream 6.4\n  R11 channels: stream 6.4; xctest-xunit\n"
        ))
        #expect(text.contains(
            "  repetitions: cells whose old- and new-code outcomes differ, and hybrid cells beside a red cell, "
                + "are run 3 times"
        ))
        #expect(text.contains("    SWIFT_DETERMINISTIC_HASHING=1: may mask order"))
        #expect(text.hasSuffix("warning: w\n"))
        #expect(MatrixRenderer.text(Self.report([Self.row("held()", .unchanged, r00: .pass, r11: .pass)]), all: true)
            .contains("M.S/held()"))
    }

    @Test("B1 leads the headline and no change count is printed")
    func brokenBase() {
        let text = MatrixRenderer.text(Self.report([], broken: "the base does not build"), all: false)
        #expect(text.hasPrefix("Base broken (B1): the base does not build; no change of outcome is counted\nheld:"))
        #expect(!text.contains("change outcome between"))
    }

    @Test("FI-10: held rows from a lossy channel read passed-or-skipped; --repeat 1 says nothing is rerun")
    func lossyHeldAndNoRepetition() {
        let text = MatrixRenderer.text(Self.report([], heldLossy: 1, runs: 1), all: false)
        #expect(text.contains("held: 1 (1 passed-or-skipped); whether they execute the change: unknown\n"))
        #expect(text.contains("  repetitions: none (--repeat 1): no cell is rerun, so FLAKY cannot be read (EX-5)\n"))
    }

    @Test("FI-9: the report carries no deny-listed phrase; without findings the JSON still validates (RP-5)")
    func denyListAndJSON() throws {
        let report = Self.report([Self.row("flips()", .unchanged, r00: .pass, r11: .crash)])
        #expect(DenyList.violations(in: MatrixRenderer.text(report, all: true)).isEmpty)
        let errors = try SchemaValidator.standard().errors(in: try MatrixRenderer.json(report))
        #expect(errors.isEmpty, "\(errors)")
    }
}
