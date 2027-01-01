import Foundation
import TDReviewCore
import Testing

/// §11.4: `docs/conformance-spec.md` has a scenario for every rule in both directions, every class, outcome and flag,
/// and each fixture it names expects what its row says.
@Suite("Conformance spec: complete, and its fixtures expect what it says (§11.4)")
struct ConformanceSpecTests {
    private static let flags = [
        "assertion_site", "case_identity", "exclude_granularity", "in_process_parallelism", "isolated_run",
        "per_test_coverage", "randomised_inputs", "reports_expected_failure", "reports_skipped", "reports_xpass",
        "stack_frames",
    ]

    /// Every outcome's label, reasons and counts left out.
    private static let outcomes: [Outcome] = [
        .pass, .xpass, .fail(site: .assertion), .fail(site: .setup), .fail(site: .outside), .error, .crash, .timeout,
        .skipped, .xfail, .dncUnit, .dncCollateral, .dncTarget, .harnessIncompatible(reason: ""), .notRun,
        .unattributed, .cancelled, .infra(raw: nil), .flaky(failures: 1, runs: 2), .unconfirmed, .absent,
        .notMeaningful,
    ]

    private static func label(_ outcome: Outcome) -> String {
        switch outcome {
        case .harnessIncompatible: "HARNESS-INCOMPATIBLE"
        case .flaky: "FLAKY"
        default: outcome.label
        }
    }

    /// Whether a key's cell label (a trailing `*` matches a prefix) is the outcome the spec writes.
    private static func matches(_ label: String?, _ outcome: String) -> Bool {
        guard let label else { return false }
        let stem = label.hasSuffix("*") ? String(label.dropLast()) : label
        // Only these two carry a reason or a count in parentheses; FAIL's site and DNC's extent decide rules.
        let hasDetail = ["HARNESS-INCOMPATIBLE", "FLAKY"].contains(outcome)
        return stem == outcome || (hasDetail && stem.hasPrefix(outcome + "("))
    }

    @Test("Every rule has a firing and a quiet scenario, and every class, outcome and flag has one")
    func complete() throws {
        let rules = try ConformanceScenario.all(in: "Rules")
        let firing = Set(rules.filter { !$0.isQuiet }.map(\.subject))
        #expect(firing == Set(RuleID.tableRules.map(\.rawValue)))
        #expect(Set(rules.filter(\.isQuiet).map(\.subject)) == firing.subtracting(["Z1"]))
        let classes = try ConformanceScenario.all(in: "Change classes")
        #expect(classes.map(\.subject) == ChangeClass.allCases.map(\.rawValue))
        #expect(try ConformanceScenario.all(in: "Outcomes").map(\.subject) == Self.outcomes.map(Self.label))
        #expect(try Set(ConformanceScenario.all(in: "Capability flags").map(\.subject)) == Set(Self.flags))
    }

    @Test("The counts the document opens with are the tables' own")
    func counts() throws {
        let text = try String(contentsOf: ConformanceScenario.document, encoding: .utf8)
        for (name, section) in [("Rules", "Rules"), ("Classes", "Change classes"), ("Outcomes", "Outcomes")] {
            let rows = try ConformanceScenario.all(in: section)
            let subjects = Set(rows.map(\.subject))
            let covered = subjects.subtracting(rows.filter { $0.fixture == nil }.map(\.subject)).count
            #expect(text.contains("**\(name): \(covered) of \(subjects.count)"), "\(name)")
        }
    }

    @Test("Every fixture named is committed, and a row without one names a test that exists or its milestone")
    func references() throws {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let names = Set(PlantedFixture.files(in: tests).compactMap { $0.split(separator: "/").last.map(String.init) })
        for section in ["Rules", "Change classes", "Outcomes", "Capability flags"] {
            for scenario in try ConformanceScenario.all(in: section) {
                if scenario.fixture != nil {
                    #expect(try scenario.variant() != nil, "\(scenario)")
                } else if let test = scenario.swift.split(separator: " ").first(where: { $0.hasSuffix("Tests") }) {
                    #expect(names.contains(test + ".swift"), "\(scenario)")
                } else {
                    #expect(scenario.swift.hasPrefix("not yet: "), "\(scenario)")
                }
            }
        }
    }

    @Test("A rule's fixture expects the class, cells, finding and level its scenario states")
    func rules() throws {
        for scenario in try ConformanceScenario.all(in: "Rules") {
            guard let variant = try scenario.variant() else { continue }
            let expected = scenario.cells[2]
            #expect(scenario.isQuiet ? variant.forbidden.contains(scenario.subject)
                : variant.expectedToFire.contains(scenario.subject), "\(scenario)")
            if expected.hasPrefix("run: ") {
                #expect(expected == (scenario.isQuiet ? "run: not " : "run: ") + scenario.subject, "\(scenario)")
                #expect((variant.runFires ?? []).contains(scenario.subject) != scenario.isQuiet, "\(scenario)")
                continue
            }
            let halves = expected.components(separatedBy: " → ")
            try #require(halves.count == 2, "\(scenario)")
            let shape = halves[0].components(separatedBy: " · ")
            let row = variant.rows.first { row in
                row.class == shape[0] && row.cells?.count == shape.count - 1 && shape.dropFirst().allSatisfy { cell in
                    let parts = cell.components(separatedBy: " ")
                    return parts.count == 2 && Self.matches(row.cells?[parts[0]], parts[1])
                } && (row.primary.map { halves[1].hasPrefix("\($0) (\(row.level ?? ""))") } ?? true)
            }
            #expect(row != nil, "\(scenario): no row of the fixture expects \(expected)")
            #expect(halves[1].hasSuffix("not \(scenario.subject)") == scenario.isQuiet, "\(scenario)")
            if !scenario.isQuiet { #expect(halves[1].hasPrefix(scenario.subject + " ("), "\(scenario)") }
        }
    }

    @Test("A class's fixture has a row of that class, and an outcome's a cell with that outcome")
    func classesAndOutcomes() throws {
        for scenario in try ConformanceScenario.all(in: "Change classes") {
            guard let variant = try scenario.variant() else { continue }
            #expect(variant.rows.contains { $0.class == scenario.subject }, "\(scenario)")
        }
        for scenario in try ConformanceScenario.all(in: "Outcomes") {
            guard let variant = try scenario.variant() else { continue }
            let labels = variant.rows.flatMap { ($0.cells ?? [:]).values }
            #expect(labels.contains { Self.matches($0, scenario.subject) }, "\(scenario)")
        }
    }

    @Test("A flag's row names the rules §11.2 disables, and its fixture expects what the row says of them")
    func flagFixtures() throws {
        let disables: [String: Set<String>] = [
            "reports_skipped": Self.rules(requiring: .reportsSkipped),
            "reports_expected_failure": Self.rules(requiring: .reportsExpectedFailure),
            "reports_xpass": Self.rules(requiring: .reportsXPass),
            "per_test_coverage": ["C1a", "C1b", "C5"],
        ]
        for scenario in try ConformanceScenario.all(in: "Capability flags") {
            guard let variant = try scenario.variant() else { continue }
            let sentence = scenario.cells[2].components(separatedBy: ".")[0]
            let parts = sentence.components(separatedBy: ": ")
            try #require(parts.count == 2, "\(scenario): \(sentence)")
            let rules = Set(parts[1].components(separatedBy: ", ").filter { RuleID(rawValue: $0) != nil })
            #expect(!rules.isEmpty, "\(scenario)")
            switch parts[0] {
            case "disabled":
                #expect(scenario.cells[1] == "false" && rules == disables[scenario.subject], "\(scenario)")
                #expect(rules.isSubset(of: variant.disabled ?? []), "\(scenario)")

            case "fires":
                #expect(rules.isSubset(of: variant.expectedToFire), "\(scenario)")

            case "quiet":
                #expect(rules.isSubset(of: variant.forbidden), "\(scenario)")

            default:
                Issue.record("\(scenario): \(parts[0]) is not disabled, fires or quiet")
            }
        }
    }

    private static func rules(requiring requirement: Requirement) -> Set<String> {
        Set((RuleTableValidator.capabilityRules[requirement] ?? []).map(\.rawValue))
    }
}
