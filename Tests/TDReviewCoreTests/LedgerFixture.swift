import Foundation
@testable import TDReviewCore

/// Appendix A's `ledger-pr42` in its M1 variant (no coverage, no providers, no EX-7, no commit
/// review): 208 held rows plus the seven test rows of A.1, with A.1's hunks and `[static]` links.
enum LedgerFixture {
    static let money = "Sources/Ledger/Money.swift"
    static let rounding = HunkID(path: money, start: 41, end: 58)
    static let total = HunkID(path: money, start: 12, end: 19)
    static let formatter = HunkID(path: "Sources/Ledger/Formatter.swift", start: 88, end: 95)
    static let exchange = HunkID(path: "Sources/Ledger/Exchange.swift", start: 1, end: 30)
    /// A.1's C1a hunk: no row links it (M1 has no coverage, so it carries no finding).
    static let formattedLocale = HunkID(path: money, start: 102, end: 110)

    /// A.1's symbol for each hunk.
    static let symbols: [HunkID: ChangedSymbol] = [
        rounding: ChangedSymbol(name: "rounded", container: "Money", display: "rounded()", kind: "function"),
        total: ChangedSymbol(name: "total", container: "Money", display: "total(of:)", kind: "function"),
        formatter: ChangedSymbol(name: "formatAmount", container: nil, display: "formatAmount(_:)", kind: "function"),
        exchange: ChangedSymbol(name: "convert", container: nil, display: "convert(_:rate:)", kind: "function"),
        formattedLocale: ChangedSymbol(
            name: "formatted", container: "Money", display: "formatted(locale:)", kind: "function"
        ),
    ]

    static func key(_ suite: String, _ name: String) -> TestKey {
        TestKey(module: "LedgerTests", suitePath: [suite], name: name)
    }

    static func row(
        _ key: TestKey,
        _ changeClass: ChangeClass,
        _ cells: [Arm: Outcome],
        facts: RowFacts = RowFacts(),
        evidence: [Arm: IssueEvidence] = [:],
        line: Int? = nil
    ) -> MatrixRow {
        let baseKey = changeClass == .new ? nil : key
        let headKey = changeClass == .dropped ? nil : key
        var row = MatrixRow(
            key: key,
            baseKey: baseKey,
            headKey: headKey,
            changeClass: changeClass,
            framework: "swift-testing",
            file: "Tests/LedgerTests/\(key.suitePath[0]).swift",
            cells: Arm.allCases.map { arm in
                // E18, RP-3: a test missing on the arm's test side reads `—` (ABSENT); other unused cells `·`.
                let absent = (arm.tests == .base ? baseKey : headKey) == nil
                let outcome = cells[arm] ?? (absent ? .absent : .notMeaningful)
                return ArmCell(arm: arm, cell: CellResult(outcome: outcome, issues: evidence[arm].map { [$0] } ?? []))
            },
            facts: facts,
            // ID-6: a test present on both sides matched by key, as the matcher reports it.
            match: baseKey != nil && headKey != nil ? TestMatch(method: .key, score: 1, threshold: 1) : nil
        )
        row.changesOutcome = MatrixBuilder.changesOutcome(row, tier: .two)
        row.headTest = line.map { TestDeclaration(key: key, span: LineSpan(start: $0, end: $0 + 4)) }
        return row
    }

    static let truncates = key("LegacyTests", "testTruncatesNegative()")
    static let formats = key("FormatterTests", "formatsZeroAmount()")
    static let totalOfEmpty = key("MoneyTests", "totalOfEmptyIsZero()")
    static let parses = key("MoneyTests", "parsesCurrencyCode()")
    static let expires = key("ClockTests", "expiresAfterTimeout()")
    static let converts = key("ExchangeTests", "convertsWithRate(rate:)")
    static let roundsNegative = key("MoneyTests", "roundsNegativeHalfAwayFromZero()")

    /// NO-2, E152: a FAIL@A cell's evidence, as swift-testing 6.4 writes a check that two values are equal. A.5 gives
    /// the dropped test's (`LegacyTests.swift:27`); the other two are this fixture's own.
    static func failure(_ suite: String, line: Int, _ given: String, gave value: String, not expected: String)
        -> IssueEvidence {
        IssueEvidence(
            location: IssueLocation(path: "Tests/LedgerTests/\(suite).swift", line: line),
            message: "Expectation failed: \(given) == \(expected)",
            details: ["\(given) == \(expected) → false", "\(given) → \(value)"], site: .assertion
        )
    }

    static var rows: [MatrixRow] {
        let failA = Outcome.fail(site: .assertion)
        let rounded = "Money(-2.5).rounded()"
        let flagged = [
            row(
                truncates, .dropped, [.r00: .pass, .r10: failA],
                evidence: [.r10: failure("LegacyTests", line: 27, rounded, gave: "-3", not: "-2")]
            ),
            row(
                formats, .unchanged, [.r00: .pass, .r11: failA],
                evidence: [.r11: failure("FormatterTests", line: 14, "formatAmount(0)", gave: #""0""#, not: #""0.00""#)]
            ),
            row(
                totalOfEmpty, .modifiedAssertive, [.r00: .pass, .r10: .pass, .r01: .pass, .r11: .pass],
                facts: RowFacts(direction: .looser, reasons: ["== → <="]), line: 31
            ),
            row(parses, .new, [.r01: .pass, .r11: .pass]),
            row(expires, .unchanged, [.r00: .pass, .r11: .flaky(failures: 2, runs: 3)]),
            row(converts, .new, [.r01: .dncUnit, .r11: .pass]),
            row(
                roundsNegative, .new, [.r01: failA, .r11: .pass],
                evidence: [.r01: failure("MoneyTests", line: 52, rounded, gave: "-2", not: "-3")]
            ),
        ]
        let held = (1...208).map { index in
            row(key("HeldTests", "held\(String(format: "%03d", index))()"), .unchanged, [.r00: .pass, .r11: .pass])
        }
        return flagged + held
    }

    static var linkage: LinkageReport {
        let links: [TestKey: [HunkID]] = [
            truncates: [rounding], formats: [formatter], totalOfEmpty: [total], converts: [exchange],
            roundsNegative: [rounding],
        ]
        let hunks = [rounding, total, formatter, exchange, formattedLocale].map { id in
            let symbol = symbols[id].map { [$0] } ?? []
            return ProductionHunk(
                id: id, path: id.path, module: "Ledger", change: id == exchange ? .added : .modified,
                spans: HunkSpans(
                    preImage: id == exchange ? nil : LineSpan(start: id.start, end: id.end),
                    postImage: LineSpan(start: id.start, end: id.end)
                ),
                symbols: HunkSymbols(base: id == exchange ? [] : symbol, head: symbol)
            )
        }
        return LinkageReport(
            state: .built, hunks: hunks,
            rows: links.map { key, ids in
                RowHunkLinks(
                    key: key, links: ids.map { HunkLink(hunk: $0, via: .static, sides: [.head], symbols: ["s"]) }
                )
            },
            moduleReach: ModuleReach(reach: ["LedgerTests": ["Ledger"]])
        )
    }

    /// A.1's arms: all four ran, each reading the tests it has a cell for.
    static func arms(_ rows: [MatrixRow]) -> [ArmResult] {
        let fingerprint = EnvironmentFingerprint([
            "os": "macOS 27.3", "toolchain": "Swift 6.4", "architecture": "arm64", "channels": "swift-testing-stream",
        ])
        return Arm.allCases.map { arm in
            let tests = rows.compactMap { row -> TestRunResult? in
                guard let cell = row.cells.first(where: { $0.arm == arm })?.cell,
                      ![.notMeaningful, .absent].contains(cell.outcome) else {
                    return nil
                }
                return TestRunResult(key: row.key, runnerID: row.key.description, file: row.file, cell: cell)
            }
            return ArmResult(
                arm: arm, status: .ran, tests: tests, channels: ["swift-testing-stream"], fingerprint: fingerprint,
                key: ArmKeyFixture.key(arm, fingerprint: fingerprint)
            )
        }
    }

    /// A.1's pinned controls.
    static let controls = [
        DeterminismControl(
            name: "hashing", setting: "SWIFT_DETERMINISTIC_HASHING=1", mayMask: "Set/Dictionary order bugs"
        ),
        DeterminismControl(name: "time zone", setting: "TZ=UTC", mayMask: "time-zone-dependent bugs"),
        DeterminismControl(
            name: "locale", setting: "LC_ALL=en_US_POSIX", mayMask: "locale-dependent formatting bugs"
        ),
    ]

    /// The production files behind A.1's hunks, and the test files its rows live in.
    static let changedPaths = [
        production("Sources/Ledger/Exchange.swift", .added),
        production("Sources/Ledger/Formatter.swift", .modified), production(money, .modified),
        test("ExchangeTests", .added), test("LegacyTests", .deleted), test("MoneyTests", .modified),
    ]

    private static func production(_ path: String, _ change: ChangedPath.Change) -> ChangedPath {
        ChangedPath(path: path, change: change, pathClass: .production, module: "Ledger")
    }

    private static func test(_ suite: String, _ change: ChangedPath.Change) -> ChangedPath {
        ChangedPath(path: "Tests/LedgerTests/\(suite).swift", change: change, pathClass: .test, module: "LedgerTests")
    }

    static func outcome() throws -> FindingsOutcome {
        var context = FindingsContext(
            tier: .two, arms: [],
            capabilities: [
                FrameworkCapabilities(framework: "swift-testing", flags: FindingsFixture.flags(lossy: false)),
            ],
            baseBroken: nil
        )
        context.linkage = linkage
        return FindingsEngine(table: try RuleTable.standard(), context: context).evaluate(rows)
    }
}
