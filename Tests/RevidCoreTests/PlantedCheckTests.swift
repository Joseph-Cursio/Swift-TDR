import Foundation
import Testing

/// The planted harness's comparison is itself falsifiable (E96): a report that matches the key
/// gives no problem, and each kind of mismatch gives one.
@Suite("Planted harness: the answer-key comparison (E96)")
struct PlantedCheckTests {
    /// A one-row report: `discountsPrice()` new, N1 expected, R01 FAIL@A and R11 PASS, plus C3.
    static let report = """
        {"rows": [{"id": {"module": "ShopTests", "name": "discountsPrice()", "suite_path": []},
          "class": "new", "facts": {"flags": [], "direction": "looser"},
          "cells": {"R01": {"label": "FAIL@A"}, "R11": {"label": "PASS"}},
          "verdict": {"primary": "N1", "level": "expected", "annotations": [],
            "findings": [{"rule": "N1", "annotations": ["note one"], "why_benign": "a targeted generator",
              "escalation": "links Sources/Shop/Price.swift:4"}]}}],
         "run_findings": [{"rule": "C3"}],
         "header": {"disclosures": ["coverage: none"], "disabled_rules": [{"rules": ["C1a", "C5"]}]}}
        """

    static func variant(_ json: String) throws -> PlantedVariant {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(PlantedVariant.self, from: Data(json.utf8))
    }

    @Test("A matching key gives no problem")
    func matching() throws {
        let variant = try Self.variant("""
            {"name": "planted", "role": "planted", "describe": "d", "row_count": 1, "run_fires": ["C3"],
             "must_not_fire": ["N3"], "disclosures": ["coverage"], "disabled": ["C5"],
             "rows": [{"test": "ShopTests/discountsPrice()", "class": "new", "primary": "N1", "level": "expected",
               "cells": {"R01": "FAIL*", "R11": "PASS"}, "fires": ["N1"], "must_not_fire": ["N1i"],
               "annotations": ["note"], "absent_annotations": ["fixed-seed"], "direction": "looser",
               "why_benign": ["targeted"], "escalation": ["Price.swift:4"]}],
             "absent_disclosures": ["first property-test library"]}
            """)
        #expect(PlantedCheck.problems(variant, try PlantedReport(Self.report)).isEmpty)
    }

    @Test("Each kind of mismatch is reported")
    func mismatches() throws {
        let variant = try Self.variant("""
            {"name": "control", "role": "control", "describe": "d", "row_count": 2, "run_fires": ["C2"],
             "must_not_fire": ["N1", "C3"], "disclosures": ["NO-6"], "absent_disclosures": ["coverage"],
             "disabled": ["C4"],
             "rows": [{"test": "ShopTests/discountsPrice()", "class": "modified-assertive", "primary": "N3",
               "level": "note", "cells": {"R01": "PASS"}, "fires": ["N3"], "must_not_fire": ["N1"],
               "flags": ["randomised-inputs"], "annotations": ["S4 excluded"], "absent_annotations": ["one"],
               "direction": "looser (domain)", "why_benign": ["budget"], "escalation": ["Discount.swift"]},
               {"test": "ShopTests/missing()"}]}
            """)
        let problems = PlantedCheck.problems(variant, try PlantedReport(Self.report))
        #expect(problems == [
            "ShopTests/discountsPrice(): class new, expected modified-assertive",
            "ShopTests/discountsPrice(): primary N1, expected N3",
            "ShopTests/discountsPrice(): level expected, expected note",
            "ShopTests/discountsPrice(): direction looser, expected looser (domain)",
            "ShopTests/discountsPrice(): R01 FAIL@A, expected PASS",
            "ShopTests/discountsPrice(): N3 did not fire",
            "ShopTests/discountsPrice(): N1 fired",
            "ShopTests/discountsPrice(): no flag randomised-inputs",
            "ShopTests/discountsPrice(): no annotation containing \"S4 excluded\"",
            "ShopTests/discountsPrice(): an annotation contains \"one\"",
            "ShopTests/discountsPrice(): no why_benign containing \"budget\"",
            "ShopTests/discountsPrice(): no escalation containing \"Discount.swift\"",
            "no row ShopTests/missing()",
            "1 rows, expected 2",
            "run finding C2 missing",
            "N1 fired",
            "C3 fired",
            "no disclosure containing \"NO-6\"",
            "a disclosure contains \"coverage\"",
            "C4 not listed as disabled",
        ])
    }

    @Test("A known gap excuses only the mismatches it lists, and a listed one that stops occurring fails")
    func knownGapTriage() {
        let gap = PlantedKnownGap(requirement: "SW-16b", reason: "r", mismatches: ["a", "gone"])
        let triage = PlantedCheck.triage(["a", "b"], gap)
        #expect(triage.expected == ["a"])
        #expect(triage.unexpected == ["b", "known gap lists \"gone\", which no longer occurs; drop it from the key"])
        let none = PlantedCheck.triage(["a"], nil)
        #expect(none.expected.isEmpty && none.unexpected == ["a"])
    }

    @Test("A row with no direction reads none")
    func noDirection() throws {
        let json = Self.report.replacingOccurrences(of: ", \"direction\": \"looser\"", with: "")
        let undirected = try PlantedReport(json)
        #expect(undirected.rows.first?.direction == "none")
    }

    @Test("A cell pattern ending in * matches a prefix; otherwise the label must be equal")
    func cellPatterns() {
        let label = "HARNESS-INCOMPATIBLE(GaugeTests: target-declaration (SW-9))"
        #expect(PlantedCheck.matches(label, "HARNESS-INCOMPATIBLE*"))
        #expect(!PlantedCheck.matches("FAIL@A", "FAIL"))
        #expect(PlantedCheck.matches("FAIL@A", "FAIL@A"))
    }
}
