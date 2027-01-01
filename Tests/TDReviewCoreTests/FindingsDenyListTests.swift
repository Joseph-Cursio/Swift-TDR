@testable import TDReviewCore
import Testing

private typealias Fixture = FindingsFixture

private let failA = Outcome.fail(site: .assertion)
private let flaky = Outcome.flaky(failures: 2, runs: 3)

/// FI-9 across the report's variants: every template a run can print, rendered and checked
/// against the deny list, and every finding text a sample of rows across classes produces.
@Suite("FI-9: rendered reports and finding texts pass the deny list")
struct FindingsDenyListTests {
    private static let suspects = [PlacedTest(key: Fixture.key("t()"))]

    static var variants: [ReportVariant] {
        let hunk = Fixture.hunk("Sources/Lib/A.swift", 1, 4)
        var crashed = Fixture.context()
        crashed.arms = [
            ArmResult(
                arm: .r11, status: .ran, fingerprint: EnvironmentFingerprint([:]), isolatedReruns: 3,
                unreproducedCrashes: [
                    UnreproducedCrash(processes: 1, suspects: Self.suspects, rerunAlone: Self.suspects),
                    UnreproducedCrash(processes: 2, suspects: Self.suspects, rerunAlone: [], rerunFor: .r01),
                ],
                key: ArmKeyFixture.key(.r11, fingerprint: EnvironmentFingerprint([:]))
            ),
        ]
        var blast = Fixture.linkage(["t0()": [hunk]])
        blast.moduleReach = ModuleReach(reach: ["LibTests": ["Lib"], "OtherTests": ["Other"]])
        let outside = (0..<3).map { index in
            var row = Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "o\(index)()")
            row.key = TestKey(module: "OtherTests", suitePath: ["S"], name: "o\(index)()")
            return row
        }
        return [
            ReportVariant(
                name: "tier 0",
                rows: [
                    Fixture.row(.new, [.r11: .pass], name: "n()"),
                    Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "u()"),
                    Fixture.row(.silenced, [.r00: .skipped], name: "s()"),
                ],
                context: Fixture.context(tier: .zero),
                markers: ["not evaluated at tier 0 (R01, R10 not run, EX-1)", "R01 not run (tier 0)"]
            ),
            ReportVariant(
                name: "tier 1",
                rows: [
                    Fixture.row(.supportAffected, [.r00: .pass, .r01: .pass, .r11: .pass], name: "s()"),
                    Fixture.row(.new, [.r01: failA, .r11: .pass], name: "n()"),
                ],
                context: Fixture.context(tier: .one),
                markers: ["not evaluated at tier 1 (R10 not run, EX-1)", "R10 not run (tier 1)"]
            ),
            ReportVariant(
                name: "xctest rows",
                rows: [
                    Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "held()", framework: "xctest"),
                    Fixture.row(.dropped, [.r00: .pass, .r10: .pass], name: "x2()", framework: "xctest"),
                ],
                context: Fixture.context(),
                markers: ["disabled (xctest rows)", "passed-or-skipped (xctest)", "(1 passed-or-skipped)"]
            ),
            ReportVariant(
                name: "unknown framework",
                rows: [Fixture.row(.unchanged, [.r00: .pass, .r11: failA], framework: "quick")],
                context: Fixture.context(),
                markers: ["channel unknown, read as lossy"]
            ),
            ReportVariant(
                name: "linkage not built",
                rows: [Fixture.row(.dropped, [.r00: .pass, .r10: failA])],
                context: Fixture.context(linkage: .notBuilt("x")),
                markers: ["linkage: not built (x)", "static linkage not built (x)"]
            ),
            ReportVariant(
                name: "linkage built, escalations",
                rows: [
                    Fixture.row(.new, [.r01: .pass, .r11: .pass], name: "n3()"),
                    Fixture.row(.dropped, [.r00: .pass, .r10: .dncUnit], name: "gone()"),
                ],
                context: Fixture.context(linkage: Fixture.linkage(
                    ["n3()": [hunk]], diagnostics: ["gone()": [Fixture.hunk("Sources/Lib/B.swift", 2, 3)]]
                )),
                markers: ["which no N1/N6/M3/M5/M10 row links", "which no new or modified test links", "[diagnostic]"]
            ),
            ReportVariant(
                name: "test-only PR with C2 and C3",
                rows: [
                    Fixture.row(.modifiedAssertive, [.r00: .pass, .r10: .pass, .r01: failA, .r11: failA], name: "m()"),
                    Fixture.row(.dropped, [.r00: .pass, .r10: .pass], name: "x2()"),
                ],
                context: ReportFixture.testOnly(),
                markers: ["Run: C2 Test-only change moved outcomes", "C3 Test-only PR", "the PR has no production diff"]
            ),
            ReportVariant(
                name: "C4", rows: outside, context: Fixture.context(linkage: blast),
                markers: ["C4 Wide blast radius (suspicious): 3 changed outcomes"]
            ),
            ReportVariant(
                name: "CR1",
                rows: [Fixture.row(.unchanged, [.r00: .pass, .r11: .pass])],
                context: crashed,
                markers: ["CR1 Unreproduced crash (note): R11: a test process crashed"]
            ),
            ReportVariant(
                name: "grouped table",
                rows: (0..<5).map { index in
                    Fixture.withIssue(
                        Fixture.row(.unchanged, [.r00: .pass, .r11: failA], name: "g\(index)()"), .r11, "boom"
                    )
                } + (0..<3).map { Fixture.row(.unchanged, [.r00: .pass, .r11: flaky], name: "f\($0)()") },
                context: Fixture.context(),
                markers: ["U2 ×5 Regression", "×3 R11 FLAKY(2/3)"]
            ),
            ReportVariant(
                name: "other neutral collapse",
                rows: [
                    Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "held()"),
                    Fixture.row(.unchanged, [.r00: failA, .r11: .fail(site: .setup)], name: "u4()"),
                ],
                context: Fixture.context(),
                markers: ["… 1 held and 1 other neutral rows collapsed (--all)", "1 other neutral"]
            ),
            ReportVariant(
                name: "deleted test target",
                rows: [Fixture.row(.dropped, [.r00: .pass, .r10: .harnessIncompatible(reason: "target removed")])],
                context: Fixture.context(),
                markers: ["deleted test targets: their 1 dropped test(s)", "guarantees removed: 1 (1 indeterminate)"]
            ),
            ReportVariant(
                name: "no new tests, removed guarantees",
                rows: [
                    Fixture.row(.unchanged, [.r00: .pass, .r11: .pass], name: "held()"),
                    Fixture.row(.dropped, [.r00: .pass, .r10: flaky], name: "gone()"),
                ],
                context: Fixture.context(),
                markers: ["no new or modified tests", "guarantees removed: 1 (1 indeterminate)"]
            ),
            ReportVariant(
                name: "base broken",
                rows: [Fixture.row(.unchanged, [.r00: .pass, .r11: failA])],
                context: Fixture.context(baseBroken: "the base does not build"),
                markers: ["Base broken (B1): the base does not build"]
            ),
            // E100: the head line, its diagnostic and the lead; headline.head_broken in a validated document.
            ReportVariant(
                name: "head build failed",
                rows: [
                    Fixture.row(.unchanged, [.r00: .pass, .r11: .dncTarget], name: "u()"),
                    Fixture.row(
                        .supportAffected, [.r00: .pass, .r01: .pass, .r10: .dncTarget, .r11: .dncTarget], name: "s()"
                    ),
                ],
                context: HeadFailureFixture.context(HeadFailureFixture.blockedArms()),
                markers: [
                    "Head build failed (R10, R11 build-failed): Package.swift does not build",
                    "  Package.swift:56:8: 'treatAllWarnings(as:_:)' is unavailable",
                    "lead: head build failed, no change of outcome counted: hunk view first",
                ]
            ),
        ]
    }

    @Test("Each variant renders its templates, and no text, the comment's included, trips the deny list",
          arguments: variants)
    func rendered(_ variant: ReportVariant) throws {
        let report = try ReportFixture.report(variant.rows, context: variant.context)
        let terminal = MatrixRenderer.text(report, all: false)
        let full = MatrixRenderer.text(report, all: true)
        let comment = MarkdownComment.render(report)
        for marker in variant.markers {
            #expect(terminal.contains(marker), "missing '\(marker)' in:\n\(terminal)")
        }
        for text in [terminal, full, comment] {
            #expect(DenyList.violations(in: text).isEmpty, "\(DenyList.violations(in: text))")
        }
    }

    /// The outcomes the sample draws each cell of a two-cell class from.
    static let pairOutcomes: [Outcome] = [
        .pass, failA, .fail(site: .setup), .error, .dncUnit, .skipped, .xfail, .xpass, flaky,
        .harnessIncompatible(reason: "overlay"),
    ]

    /// The outcomes the sample draws each cell of a four-cell class from.
    static let quadOutcomes: [Outcome] = [.pass, failA, .dncUnit, .skipped, flaky]

    /// Every combination of the sample's outcomes over the cells `changeClass` reads.
    static func sample(_ changeClass: ChangeClass, framework: String) -> [MatrixRow] {
        let arms = ClassReads.readSet(changeClass)
        let outcomes = arms.count > 2 ? quadOutcomes : pairOutcomes
        var combinations: [[Arm: Outcome]] = [[:]]
        for arm in arms {
            combinations = combinations.flatMap { partial in
                outcomes.map { outcome in partial.merging([arm: outcome]) { $1 } }
            }
        }
        return combinations.enumerated().map { index, cells in
            Fixture.row(
                changeClass, cells, name: "t\(index)()", framework: framework,
                facts: RowFacts(direction: changeClass.isModified ? .looser : nil)
            )
        }
    }

    @Test("FI-9: every label, long label, title, escalation and annotation of a row sample passes")
    func findingTexts() throws {
        let contexts = [
            Fixture.context(),
            ReportFixture.testOnly(Fixture.context(linkage: Fixture.linkage([:]))),
            Fixture.context(tier: .zero),
        ]
        var texts: Set<String> = []
        for changeClass in ChangeClass.allCases {
            for (index, context) in contexts.enumerated() {
                let framework = ["swift-testing", "xctest", "quick"][index]
                for row in try Fixture.evaluate(Self.sample(changeClass, framework: framework), context: context).rows {
                    let verdict = try #require(row.verdict)
                    texts.formUnion(verdict.annotations)
                    for finding in verdict.findings {
                        texts.formUnion([finding.label, finding.longLabel, finding.title] + finding.annotations)
                        texts.formUnion(finding.remarks.map(\.text))
                        texts.formUnion([finding.escalation, finding.reason].compactMap(\.self))
                    }
                }
            }
        }
        #expect(texts.count > 50)
        for text in texts.sorted() {
            #expect(DenyList.violations(in: text).isEmpty, "\(text)")
        }
    }
}
