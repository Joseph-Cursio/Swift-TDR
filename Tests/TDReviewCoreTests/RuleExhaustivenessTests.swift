@testable import TDReviewCore
import Testing

/// Sample values of every ``Outcome`` case (E50). The samples sit in the exhaustive switch of
/// ``samples(of:)``, so a new case fails to compile until the switch gives its samples; it also
/// needs a representative in ``representatives``, which `distinctCases` checks.
enum OutcomeSamples {
    /// One value per case, in declaration order; ``samples(of:)`` expands each.
    static let representatives: [Outcome] = [
        .pass, .xpass, .fail(site: .assertion), .error, .crash, .timeout, .skipped, .xfail, .dncUnit, .dncCollateral,
        .dncTarget, .harnessIncompatible(reason: "r"), .notRun, .unattributed, .cancelled, .infra(raw: nil),
        .flaky(failures: 1, runs: 3), .unconfirmed, .absent, .notMeaningful,
    ]

    /// How many cases ``Outcome`` has: every case named in ``samples(of:)``.
    static let caseCount = 20

    /// Every sample of every case.
    static let all: [Outcome] = representatives.flatMap(samples)

    /// The samples of `outcome`'s case: every value a rule can tell apart. A case with one
    /// sample keeps the representative's payload.
    static func samples(of outcome: Outcome) -> [Outcome] {
        switch outcome {
        case .fail:
            [.fail(site: .assertion), .fail(site: .setup), .fail(site: .outside)]

        case .infra:
            [.infra(raw: nil), .infra(raw: "raw")]

        case .pass, .xpass, .error, .crash, .timeout, .skipped, .xfail, .dncUnit, .dncCollateral, .dncTarget,
             .harnessIncompatible, .notRun, .unattributed, .cancelled, .flaky, .unconfirmed, .absent, .notMeaningful:
            [outcome]
        }
    }

    /// The case of `outcome`, without its payload.
    static func caseName(_ outcome: Outcome) -> String {
        String(String(describing: outcome).prefix { $0 != "(" })
    }
}

/// FI-5's enumeration, run once per test process and shared by the exhaustiveness and
/// rule-document tests.
enum EnumerationCache {
    static let shared = Result<EnumerationReport, RuleTableError> { () throws(RuleTableError) in
        RuleEnumeration.run(table: try RuleTable.standard())
    }

    static func report() throws -> EnumerationReport {
        try shared.get()
    }
}

/// FI-5 (E50): every class × every combination of the outcomes its cells can hold matches at
/// least one rule, or is stopped by the gate; the Z1 set is committed (empty).
@Suite("Rules: FI-5 exhaustiveness")
struct RuleExhaustivenessTests {
    static func report() throws -> EnumerationReport {
        try EnumerationCache.report()
    }

    @Test("The enumeration covers every class and setting")
    func size() throws {
        #expect(try Self.report().evaluations > 100_000)
    }

    @Test("No combination reaches Z1: the committed Z1 set is empty")
    func noZ1() throws {
        let report = try Self.report()
        #expect(report.z1Tuples.isEmpty, "\(report.z1Tuples.prefix(10))")
    }

    @Test("Every invariant holds on every combination")
    func invariants() throws {
        let report = try Self.report()
        #expect(report.violations.isEmpty, "\(report.violations.prefix(10))")
    }

    @Test("OutcomeSamples has one representative per case, and each case's samples are of that case")
    func distinctCases() {
        let names = OutcomeSamples.representatives.map(OutcomeSamples.caseName)
        #expect(Set(names).count == names.count)
        #expect(names.count == OutcomeSamples.caseCount)
        for representative in OutcomeSamples.representatives {
            let name = OutcomeSamples.caseName(representative)
            #expect(OutcomeSamples.samples(of: representative).allSatisfy { OutcomeSamples.caseName($0) == name })
        }
    }

    @Test("Every outcome is one of the enumeration's atoms as the rules see it")
    func atomsCoverOutcomes() {
        let context = CellContext(tier: .two, assertionSite: true)
        let atomKinds = Set(EnumerationSpace.atoms.map { kind(CellView.make(cell($0), arm: .r11, context: context)) })
        for outcome in OutcomeSamples.all {
            let view = CellView.make(cell(outcome), arm: .r11, context: context)
            #expect(atomKinds.contains(kind(view)), "\(outcome.label) reads as \(view)")
        }
    }

    private func cell(_ outcome: Outcome) -> ArmCell {
        ArmCell(arm: .r11, cell: CellResult(outcome: outcome))
    }

    /// The view without its payload text: what a rule can tell apart.
    private func kind(_ view: CellView) -> String {
        switch view {
        case .green(let xpass): "green(\(xpass))"
        case let .red(kind, atAssertion): "red(\(kind == .fail ? "fail" : "other"), \(atAssertion))"
        case .dncUnit: "D"
        case .skipped: "skipped"
        case .xfail(let reading): "xfail(\(reading.rawValue))"
        case .harnessOrInfra: "harness"
        case .gated: "gated"
        }
    }
}
