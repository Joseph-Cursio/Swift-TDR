import Foundation
import RevidCore
import Testing

/// §6.6, EX-1, EX-5, EX-13, FI-10: joining classified rows with the arms' runs.
@Suite("Matrix: cells per class and arm, change outcomes, held rows, broken base, repetition")
struct MatrixBuilderTests {
    private static func key(_ name: String, file: String? = nil) -> TestKey {
        TestKey(module: "M", suitePath: ["S"], name: name, tieBreakerFile: file)
    }

    private static func classified(
        _ name: String, _ changeClass: ChangeClass, framework: String = "swift-testing"
    ) -> ClassifiedRow {
        let key = key(name)
        return ClassifiedRow(
            key: key,
            baseKey: changeClass == .new ? nil : key,
            headKey: [.dropped].contains(changeClass) ? nil : key,
            changeClass: changeClass,
            framework: framework,
            file: "Tests/M/S.swift"
        )
    }

    private static func result(
        _ name: String, _ outcome: Outcome?, file: String? = "Tests/M/S.swift"
    ) -> TestRunResult {
        let key = TestKey(module: "M", suitePath: ["S"], name: name)
        if let outcome {
            return TestRunResult(key: key, runnerID: "M.S/\(name)", file: file, cell: CellResult(outcome: outcome))
        }
        return TestRunResult(key: key, runnerID: "M.S/\(name)", file: file, unresolved: .startedWhenProcessDied)
    }

    private static func classification(_ rows: [ClassifiedRow]) -> ClassificationResult {
        ClassificationResult(rows: rows, changedPaths: [], disclosures: [], warnings: [])
    }

    private static func labels(_ row: MatrixRow) -> [String] {
        Arm.allCases.map { row.outcome($0)?.label ?? "?" }
    }

    @Test("Tier 0: R00 and R11 where the class is meaningful, — where the test is absent, · elsewhere")
    func cellsPerClass() {
        let rows = [
            Self.classified("u()", .unchanged), Self.classified("n()", .new),
            Self.classified("d()", .dropped), Self.classified("s()", .silenced),
        ]
        let arms = [
            ArmResult(arm: .r00, status: .ran, tests: [
                Self.result("u()", .pass), Self.result("d()", .pass), Self.result("s()", .pass),
            ]),
            ArmResult(arm: .r11, status: .ran, tests: [
                Self.result("u()", .pass), Self.result("n()", .fail(site: .assertion)),
            ]),
        ]
        let matrix = MatrixBuilder(tier: .zero, arms: arms).rows(for: Self.classification(rows))
        #expect(matrix.map(Self.labels) == [
            ["PASS", "·", "·", "PASS"],
            ["—", "·", "·", "FAIL@A"],
            ["PASS", "·", "·", "—"],
            ["PASS", "·", "·", "·"],
        ])
    }

    @Test("A failed build gives DNC(target), an INFRA arm INFRA, a missing reading NOT-RUN, no outcome UNATTRIBUTED")
    func armStatuses() {
        let rows = [Self.classified("u()", .unchanged), Self.classified("v()", .unchanged)]
        let arms = [
            ArmResult(arm: .r00, status: .buildFailed, buildLog: "error: x"),
            ArmResult(arm: .r11, status: .ran, tests: [Self.result("u()", nil)]),
        ]
        let matrix = MatrixBuilder(tier: .zero, arms: arms).rows(for: Self.classification(rows))
        #expect(matrix.map(Self.labels) == [
            ["DNC(target)", "·", "·", "UNATTRIBUTED"], ["DNC(target)", "·", "·", "NOT-RUN"],
        ])
        let infra = MatrixBuilder(tier: .zero, arms: [ArmResult(arm: .r00, status: .infra, statusDetail: "x")])
        #expect(infra.rows(for: Self.classification(rows)).first?.outcome(.r00) == .infra(raw: "x"))
    }

    @Test("FI-10: only an Unchanged row with determinate P and R on the two sides changes outcome")
    func changesOutcome() {
        let rows = ["a()", "b()", "c()", "d()", "e()"].map { Self.classified($0, .unchanged) }
            + [Self.classified("m()", .modifiedStructural)]
        let arms = [
            ArmResult(arm: .r00, status: .ran, tests: [
                Self.result("a()", .pass), Self.result("b()", .pass), Self.result("c()", .fail(site: .assertion)),
                Self.result("d()", .pass), Self.result("e()", .pass), Self.result("m()", .pass),
            ]),
            ArmResult(arm: .r11, status: .ran, tests: [
                Self.result("a()", .crash), Self.result("b()", .pass), Self.result("c()", .error),
                Self.result("d()", .skipped), Self.result("e()", .xpass), Self.result("m()", .fail(site: .assertion)),
            ]),
        ]
        let builder = MatrixBuilder(tier: .zero, arms: arms)
        let matrix = builder.rows(for: Self.classification(rows))
        #expect(matrix.filter(\.changesOutcome).map(\.key.name) == ["a()"])
        let headline = builder.headline(matrix)
        #expect(headline == MatrixHeadline(baseBroken: nil, changed: 1, total: 6, held: 2))
    }

    @Test("FI-10: held rows of a lossy framework are counted as passed-or-skipped")
    func heldPassedOrSkipped() {
        let rows = [Self.classified("a()", .unchanged), Self.classified("b()", .unchanged, framework: "xctest")]
        let tests = [Self.result("a()", .pass), Self.result("b()", .pass)]
        let arms = [ArmResult(arm: .r00, status: .ran, tests: tests), ArmResult(arm: .r11, status: .ran, tests: tests)]
        let builder = MatrixBuilder(tier: .zero, arms: arms, lossyFrameworks: ["xctest"])
        let headline = builder.headline(builder.rows(for: Self.classification(rows)))
        #expect(headline.held == 2)
        #expect(headline.heldPassedOrSkipped == 1)
    }

    @Test("EX-13: a base that does not build, or with more than 20% red, is broken and nothing is counted")
    func brokenBase() {
        let rows = (0..<5).map { Self.classified("t\($0)()", .unchanged) }
        let built = MatrixBuilder(tier: .zero, arms: [ArmResult(arm: .r00, status: .buildFailed)])
        #expect(built.headline(built.rows(for: Self.classification(rows))).baseBroken == "the base does not build")

        let twoRed = (0..<5).map { Self.result("t\($0)()", $0 < 2 ? .fail(site: .assertion) : .pass) }
        let red = MatrixBuilder(tier: .zero, arms: [ArmResult(arm: .r00, status: .ran, tests: twoRed)])
        let headline = red.headline(red.rows(for: Self.classification(rows)))
        #expect(headline.baseBroken == "2 of 5 tests are red on the base (more than 20%)")
        #expect(headline.changed == nil)

        // Under B1 a FAIL → PASS row is Indeterminate(base broken): it does not change outcome
        // and is not repeated.
        let both = MatrixBuilder(tier: .zero, arms: [
            ArmResult(arm: .r00, status: .ran, tests: twoRed),
            ArmResult(arm: .r11, status: .ran, tests: (0..<5).map { Self.result("t\($0)()", .pass) }),
        ])
        let gated = both.rows(for: Self.classification(rows))
        #expect(gated.allSatisfy { !$0.changesOutcome })
        #expect(MatrixBuilder.rowsToRepeat(gated).isEmpty)

        let oneRed = (0..<5).map { Self.result("t\($0)()", $0 < 1 ? .fail(site: .assertion) : .pass) }
        let fine = MatrixBuilder(tier: .zero, arms: [ArmResult(arm: .r00, status: .ran, tests: oneRed)])
        #expect(fine.headline(fine.rows(for: Self.classification(rows))).baseBroken == nil)
    }

    @Test("ID-3: a key with a tie-breaker reads the result from its own file")
    func tieBreaker() {
        let tests = [
            Self.result("t()", .pass, file: "Tests/M/A.swift"), Self.result("t()", .error, file: "Tests/M/B.swift"),
        ]
        #expect(MatrixBuilder.reading(for: Self.key("t()", file: "Tests/M/B.swift"), in: tests)?.outcome == .error)
        // Without a tie-breaker the key names both; they disagree, so the cell says so.
        #expect(MatrixBuilder.reading(for: Self.key("t()"), in: tests)?.outcome
            == .infra(raw: "2 tests share this key after tie-breaking and their outcomes differ (ID-3)"))
    }

    @Test("ID-3: overloads in one file that agree give their shared outcome; that disagree give INFRA")
    func overloads() {
        let file = "Tests/M/A.swift"
        let agree = [Self.result("o(_:)", .pass, file: file), Self.result("o(_:)", .pass, file: file)]
        #expect(MatrixBuilder.reading(for: Self.key("o(_:)", file: file), in: agree)?.outcome == .pass)
        let differ = [Self.result("o(_:)", .pass, file: file), Self.result("o(_:)", .error, file: file)]
        let outcome = MatrixBuilder.reading(for: Self.key("o(_:)", file: file), in: differ)?.outcome
        #expect(outcome?.isBehavioural == false)
    }

    @Test("EX-5: repeats that agree keep the cell; any disagreement is FLAKY; non-behavioural repeats are left out")
    func repetition() {
        let pass = CellResult(outcome: .pass)
        let fail = CellResult(outcome: .fail(site: .assertion))
        #expect(RepetitionProtocol.combine(fail, repeats: [fail, CellResult(outcome: .error)]) == fail)
        #expect(RepetitionProtocol.combine(pass, repeats: [fail, pass]).outcome == .flaky(failures: 1, runs: 3))
        #expect(RepetitionProtocol.combine(fail, repeats: [CellResult(outcome: .unattributed)]) == fail)
        #expect(RepetitionProtocol.combine(CellResult(outcome: .skipped), repeats: [pass]).outcome == .skipped)
        #expect(RepetitionProtocol(runs: 3, repeatedRows: 0).detectionPower
            == "a test failing 10% of runs passes 3/3 about 73% of the time")
    }
}
